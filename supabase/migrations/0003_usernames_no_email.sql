-- Switch from email addresses to usernames, and remove email sending.
alter table public.profiles add column username text;
update public.profiles set username = lower(split_part(email, '@', 1)) where username is null;
alter table public.profiles alter column username set not null;
alter table public.profiles add constraint profiles_username_format check (username ~ '^[a-z0-9._-]{3,30}$');
alter table public.profiles add constraint profiles_username_key unique (username);
alter table public.profiles drop column email;

alter table public.assignments drop column email_status;

drop function public.admin_assignment_hashes();
create function public.admin_assignment_hashes()
returns table (giver uuid, receiver_present boolean, receiver_hash text, shuffled_at timestamptz, member_count int)
language sql stable security definer set search_path = public as $$
  select a.giver, a.receiver is not null, a.receiver_hash, s.created_at, s.member_count
  from public.assignments a join public.shuffles s on s.id = a.shuffle_id
  where public.is_admin();
$$;
revoke all on function public.admin_assignment_hashes() from public, anon;
grant execute on function public.admin_assignment_hashes() to authenticated;
