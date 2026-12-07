-- Admin overview of every event: members, draw status, and whether it needs a reshuffle.
create or replace function public.admin_events()
returns table (id uuid, name text, end_date date, ended boolean, created_at timestamptz,
               member_ids uuid[], shuffled_at timestamptz, draw_count int, needs_reshuffle boolean)
language sql stable security definer set search_path = public as $$
  select e.id, e.name, e.end_date, public.event_ended(e.end_date), e.created_at,
         coalesce((select array_agg(em.user_id) from public.event_members em where em.event_id = e.id), '{}'),
         s.created_at, s.member_count,
         s.id is not null and (
           -- a member who isn't in the draw
           exists (select 1 from public.event_members em where em.event_id = e.id
                   and not exists (select 1 from public.assignments a where a.shuffle_id = s.id and a.giver = em.user_id))
           -- someone in the draw (giving or receiving) who is no longer a member
           or exists (select 1 from public.assignments a where a.shuffle_id = s.id and (a.receiver is null
                   or not exists (select 1 from public.event_members em where em.event_id = e.id and em.user_id = a.giver)
                   or not exists (select 1 from public.event_members em where em.event_id = e.id and em.user_id = a.receiver)))
           -- a giver whose account was deleted
           or (select count(*) from public.assignments a where a.shuffle_id = s.id) <> s.member_count)
  from public.events e
  left join public.shuffles s on s.event_id = e.id
  where public.is_admin()
  order by public.event_ended(e.end_date), e.end_date, e.name;
$$;
revoke all on function public.admin_events() from public, anon;
grant execute on function public.admin_events() to authenticated;
