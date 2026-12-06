-- Multiple events: each event has a name, an end date, its own members and its own draw.
-- The existing draw becomes the event "Christmas Stockings 2026".

-- ───────────── Events ─────────────
create table public.events (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (length(trim(name)) > 0),
  end_date    date not null,
  created_by  uuid references public.profiles(id) on delete set null,
  created_at  timestamptz not null default now()
);
create unique index events_name_key on public.events (lower(trim(name)));
alter table public.events enable row level security;

create table public.event_members (
  event_id  uuid not null references public.events(id) on delete cascade,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  added_at  timestamptz not null default now(),
  primary key (event_id, user_id)
);
alter table public.event_members enable row level security;

-- Admins read events and memberships directly; changes go through Edge Functions.
create policy events_admin_read on public.events for select to authenticated using (public.is_admin());
create policy event_members_admin_read on public.event_members for select to authenticated using (public.is_admin());
grant select on public.events, public.event_members to authenticated;
grant select, insert, update, delete on public.events, public.event_members to service_role;

-- An event has ended once its end date has passed in the group's time zone (US Central).
create or replace function public.event_ended(p_end date)
returns boolean language sql stable set search_path = public as $$
  select (now() at time zone 'America/Chicago')::date > p_end;
$$;
grant execute on function public.event_ended(date) to authenticated, service_role;

-- ───────────── One draw per event ─────────────
alter table public.shuffles add column event_id uuid references public.events(id) on delete cascade;

with e as (
  insert into public.events (name, end_date) values ('Christmas Stockings 2026', '2026-12-25') returning id
), m as (
  insert into public.event_members (event_id, user_id) select e.id, p.id from e, public.profiles p returning 1
)
update public.shuffles set event_id = (select id from e) where true;

alter table public.shuffles alter column event_id set not null;
create unique index shuffles_event_key on public.shuffles (event_id);

-- Saves a complete draw for one event, replacing that event's previous draw.
drop function public.save_shuffle(uuid, text, jsonb);
create function public.save_shuffle(p_event uuid, p_created_by uuid, p_salt text, p_rows jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare sid bigint;
begin
  delete from public.shuffles where event_id = p_event;
  insert into public.shuffles (event_id, salt, member_count, created_by)
    values (p_event, p_salt, jsonb_array_length(p_rows), p_created_by)
    returning id into sid;
  insert into public.assignments (shuffle_id, giver, receiver, receiver_name, receiver_hash)
    select sid, (r->>'giver')::uuid, (r->>'receiver')::uuid, r->>'receiver_name', r->>'receiver_hash'
    from jsonb_array_elements(p_rows) r;
  return sid;
end $$;
revoke all on function public.save_shuffle(uuid, uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.save_shuffle(uuid, uuid, text, jsonb) to service_role;

-- Admin view of an event's draw: hashes only, never names.
-- (No argument = the oldest event, so the current app keeps working until its screens are updated.)
drop function public.admin_assignment_hashes();
create function public.admin_assignment_hashes(p_event uuid default null)
returns table (giver uuid, receiver_present boolean, receiver_hash text, shuffled_at timestamptz, member_count int)
language sql stable security definer set search_path = public as $$
  select a.giver, a.receiver is not null, a.receiver_hash, s.created_at, s.member_count
  from public.assignments a join public.shuffles s on s.id = a.shuffle_id
  where public.is_admin()
    and s.event_id = coalesce(p_event, (select id from public.events order by created_at limit 1));
$$;

-- A member's events: one row per event they belong to, with their own drawn name.
create function public.my_events()
returns table (event_id uuid, name text, end_date date, ended boolean,
               shuffled_at timestamptz, in_draw boolean, receiver_name text)
language sql stable security definer set search_path = public as $$
  select e.id, e.name, e.end_date, public.event_ended(e.end_date),
         s.created_at, a.giver is not null, a.receiver_name
  from public.event_members em
  join public.events e on e.id = em.event_id
  left join public.shuffles s on s.event_id = e.id
  left join public.assignments a on a.shuffle_id = s.id and a.giver = em.user_id
  where em.user_id = auth.uid()
  order by e.end_date, e.name;
$$;

-- Who drew whom, only once an event has ended, for that event's members and Admins.
create function public.event_matches(p_event uuid)
returns table (giver_name text, receiver_name text)
language sql stable security definer set search_path = public as $$
  select gp.first_name || ' ' || gp.last_name, a.receiver_name
  from public.events e
  join public.shuffles s on s.event_id = e.id
  join public.assignments a on a.shuffle_id = s.id
  join public.profiles gp on gp.id = a.giver
  where e.id = p_event
    and public.event_ended(e.end_date)
    and (public.is_admin()
         or exists (select 1 from public.event_members em where em.event_id = e.id and em.user_id = auth.uid()))
  order by 1;
$$;

revoke all on function public.admin_assignment_hashes(uuid), public.my_events(), public.event_matches(uuid) from public, anon;
grant execute on function public.admin_assignment_hashes(uuid), public.my_events(), public.event_matches(uuid) to authenticated;
