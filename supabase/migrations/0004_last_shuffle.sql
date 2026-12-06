-- When the names were last shuffled, for any signed-in member.
-- Returns only the time and group size: never who drew whom.
create or replace function public.last_shuffle()
returns table (shuffled_at timestamptz, member_count int)
language sql stable security definer set search_path = public as $$
  select created_at, member_count from public.shuffles order by created_at desc limit 1;
$$;
revoke all on function public.last_shuffle() from public, anon;
grant execute on function public.last_shuffle() to authenticated;
