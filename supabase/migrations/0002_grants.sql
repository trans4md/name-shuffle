-- Newer Supabase projects don't grant table access to API roles automatically.
-- Grant only what the app needs; row-level security still limits which rows each person sees.
revoke all on public.profiles, public.shuffles, public.assignments from anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, update, delete on public.profiles, public.shuffles, public.assignments to service_role;
