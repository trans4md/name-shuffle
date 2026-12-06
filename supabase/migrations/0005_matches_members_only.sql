-- Who drew whom for an ended event: visible only to that event's members.
create or replace function public.event_matches(p_event uuid)
returns table (giver_name text, receiver_name text)
language sql stable security definer set search_path = public as $$
  select gp.first_name || ' ' || gp.last_name, a.receiver_name
  from public.events e
  join public.shuffles s on s.event_id = e.id
  join public.assignments a on a.shuffle_id = s.id
  join public.profiles gp on gp.id = a.giver
  where e.id = p_event
    and public.event_ended(e.end_date)
    and exists (select 1 from public.event_members em where em.event_id = e.id and em.user_id = auth.uid())
  order by 1;
$$;
