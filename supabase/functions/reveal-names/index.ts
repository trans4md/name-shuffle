// Returns one event's real drawn names to an Admin: password required until the event has ended.
import { json, loadEvent, requireAdmin, requirePassword, serve, service } from "../_shared/common.ts";

serve(async (req, body) => {
  const me = await requireAdmin(req);
  const ev = await loadEvent(body.event_id);
  if (!ev.ended) await requirePassword(me, body.password);
  if (!ev.shuffle) return json({ names: [] });
  const { data, error } = await service.from("assignments").select("giver, receiver_name").eq("shuffle_id", ev.shuffle.id);
  if (error) throw error;
  return json({ names: data ?? [] });
});
