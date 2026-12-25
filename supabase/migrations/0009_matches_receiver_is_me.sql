-- Who drew whom for an ended event, flagging the signed-in member on both sides:
-- is_me on the row where they drew, receiver_is_me on the row where they were drawn.
-- Still visible only to that event's members.
drop function public.event_matches(uuid);
create function public.event_matches(p_event uuid)
returns table (giver_name text, receiver_name text, is_me boolean, receiver_is_me boolean)
language sql stable security definer set search_path = public as $$
  select gp.first_name || ' ' || gp.last_name, a.receiver_name, a.giver = auth.uid(), a.receiver = auth.uid()
  from public.events e
  join public.shuffles s on s.event_id = e.id
  join public.assignments a on a.shuffle_id = s.id
  join public.profiles gp on gp.id = a.giver
  where e.id = p_event
    and public.event_ended(e.end_date)
    and exists (select 1 from public.event_members em where em.event_id = e.id and em.user_id = auth.uid())
  order by 1;
$$;
revoke all on function public.event_matches(uuid) from public, anon;
grant execute on function public.event_matches(uuid) to authenticated;
