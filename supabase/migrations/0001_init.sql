-- Name Shuffle: schema, row-level security and helper functions.
-- Clients (the web app) can only read what the policies and functions below allow.
-- All changes to users and draws go through Edge Functions using the service role.

-- ───────────── Members ─────────────
create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  first_name  text not null check (length(trim(first_name)) > 0),
  last_name   text not null check (length(trim(last_name)) > 0),
  email       text not null unique,
  role        text not null default 'User' check (role in ('User', 'Admin')),
  must_change_password boolean not null default true,
  created_at  timestamptz not null default now()
);
alter table public.profiles enable row level security;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'Admin');
$$;

-- Everyone can read their own profile; Admins can read everyone's.
create policy profiles_read on public.profiles
  for select to authenticated
  using (id = auth.uid() or public.is_admin());
-- No insert/update/delete policies: those happen only in Edge Functions.

-- Lets a signed-in user clear their own "must change password" flag after changing it.
create or replace function public.mark_password_changed()
returns void language sql security definer set search_path = public as $$
  update public.profiles set must_change_password = false where id = auth.uid();
$$;

-- ───────────── Draws ─────────────
-- Only the latest shuffle is kept. Neither table has any client policy,
-- so the real drawn names and the hash salt are never readable from the app directly.
create table public.shuffles (
  id           bigint generated always as identity primary key,
  salt         text not null,
  member_count int not null,
  created_by   uuid references public.profiles(id) on delete set null,
  created_at   timestamptz not null default now()
);
alter table public.shuffles enable row level security;

create table public.assignments (
  shuffle_id    bigint not null references public.shuffles(id) on delete cascade,
  giver         uuid not null references public.profiles(id) on delete cascade,
  receiver      uuid references public.profiles(id) on delete set null,
  receiver_name text not null,
  receiver_hash text not null,
  email_status  text not null default 'pending',
  primary key (shuffle_id, giver),
  unique (shuffle_id, receiver),
  check (giver <> receiver)            -- the database itself refuses a self-draw
);
alter table public.assignments enable row level security;

-- Saves a complete draw in one transaction, replacing the previous one.
create or replace function public.save_shuffle(p_created_by uuid, p_salt text, p_rows jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare sid bigint;
begin
  delete from public.shuffles where true;
  insert into public.shuffles (salt, member_count, created_by)
    values (p_salt, jsonb_array_length(p_rows), p_created_by)
    returning id into sid;
  insert into public.assignments (shuffle_id, giver, receiver, receiver_name, receiver_hash)
    select sid, (r->>'giver')::uuid, (r->>'receiver')::uuid, r->>'receiver_name', r->>'receiver_hash'
    from jsonb_array_elements(p_rows) r;
  return sid;
end $$;
revoke all on function public.save_shuffle(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.save_shuffle(uuid, text, jsonb) to service_role;

-- Admin view of the latest draw: hashes only, never names.
create or replace function public.admin_assignment_hashes()
returns table (giver uuid, receiver_present boolean, receiver_hash text, email_status text,
               shuffled_at timestamptz, member_count int)
language sql stable security definer set search_path = public as $$
  select a.giver, a.receiver is not null, a.receiver_hash, a.email_status, s.created_at, s.member_count
  from public.assignments a join public.shuffles s on s.id = a.shuffle_id
  where public.is_admin();
$$;

-- A member's own drawn name.
create or replace function public.my_assignment()
returns table (receiver_name text, shuffled_at timestamptz)
language sql stable security definer set search_path = public as $$
  select a.receiver_name, s.created_at
  from public.assignments a join public.shuffles s on s.id = a.shuffle_id
  where a.giver = auth.uid();
$$;

revoke all on function public.is_admin(), public.mark_password_changed(),
  public.admin_assignment_hashes(), public.my_assignment() from public, anon;
grant execute on function public.is_admin(), public.mark_password_changed(),
  public.admin_assignment_hashes(), public.my_assignment() to authenticated;
