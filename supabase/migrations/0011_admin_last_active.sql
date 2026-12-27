-- When each account last used the app, for the Admin Accounts tab: the latest of the last password sign-in and
-- the last time a signed-in app checked in (session refresh, about hourly while in use). Null if never signed in.
-- Nothing new is stored; Admins and Owners only.
create function public.admin_last_active()
returns table (id uuid, last_active timestamptz)
language sql stable security definer set search_path = public as $$
  select u.id,
         greatest(u.last_sign_in_at,
                  (select max(coalesce(s.refreshed_at, s.updated_at)) from auth.sessions s where s.user_id = u.id))
  from auth.users u
  join public.profiles p on p.id = u.id
  where public.is_admin();
$$;
revoke all on function public.admin_last_active() from public, anon;
grant execute on function public.admin_last_active() to authenticated;
