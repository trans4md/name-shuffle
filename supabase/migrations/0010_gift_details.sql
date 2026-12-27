-- Optional gift theme (up to 100 characters) and price limit (whole dollars, $1-$9,999) for each event,
-- returned with the member's and the Admin's event lists.
alter table public.events
  add column gift_theme text check (gift_theme is null or char_length(gift_theme) between 1 and 100),
  add column price_limit integer check (price_limit is null or price_limit between 1 and 9999);

drop function public.my_events();
create function public.my_events()
returns table (event_id uuid, name text, end_date date, ended boolean, shuffled_at timestamptz, in_draw boolean,
               receiver_name text, gift_theme text, price_limit integer)
language sql stable security definer set search_path = public as $$
  select e.id, e.name, e.end_date, public.event_ended(e.end_date),
         s.created_at, a.giver is not null, a.receiver_name, e.gift_theme, e.price_limit
  from public.event_members em
  join public.events e on e.id = em.event_id
  left join public.shuffles s on s.event_id = e.id
  left join public.assignments a on a.shuffle_id = s.id and a.giver = em.user_id
  where em.user_id = auth.uid()
  order by e.end_date, e.name;
$$;
revoke all on function public.my_events() from public, anon;
grant execute on function public.my_events() to authenticated;

drop function public.admin_events();
create function public.admin_events()
returns table (id uuid, name text, end_date date, ended boolean, created_at timestamptz, member_ids uuid[],
               shuffled_at timestamptz, draw_count integer, needs_reshuffle boolean, gift_theme text, price_limit integer)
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
           or (select count(*) from public.assignments a where a.shuffle_id = s.id) <> s.member_count),
         e.gift_theme, e.price_limit
  from public.events e
  left join public.shuffles s on s.event_id = e.id
  where public.is_admin()
  order by public.event_ended(e.end_date), e.end_date, e.name;
$$;
revoke all on function public.admin_events() from public, anon;
grant execute on function public.admin_events() to authenticated;
