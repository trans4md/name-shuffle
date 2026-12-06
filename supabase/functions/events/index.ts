// Event management for Admins: add, edit, remove, and add or remove members.
// Changing a shuffled event's members, or removing a shuffled event, needs the Admin's password.
// An ended event's members can't change.
import { DATE_RE, HttpError, json, loadEvent, requireAdmin, requirePassword, serve, service } from "../_shared/common.ts";

const name = (v: unknown) => {
  if (typeof v !== "string" || !v.trim()) throw new HttpError(400, "Event name is required.");
  if (v.trim().length > 80) throw new HttpError(400, "Event names can be up to 80 characters.");
  return v.trim();
};
const endDate = (v: unknown) => {
  if (typeof v !== "string" || !DATE_RE.test(v) || isNaN(Date.parse(v))) throw new HttpError(400, "Choose an end date.");
  return v;
};
const ids = (v: unknown) => {
  if (!Array.isArray(v) || !v.length || !v.every((x) => typeof x === "string"))
    throw new HttpError(400, "Choose at least one member.");
  return [...new Set(v as string[])];
};
const nameTaken = (e: { code?: string } | null) => {
  if (e?.code === "23505") throw new HttpError(409, "Another event already has that name.");
  if (e) throw new HttpError(400, "Could not save the event.");
};
async function existingUsers(list: string[]) {
  const { data } = await service.from("profiles").select("id").in("id", list);
  if ((data?.length ?? 0) !== list.length) throw new HttpError(404, "One of those members no longer exists.");
}

serve(async (req, body) => {
  const me = await requireAdmin(req);

  switch (body.action) {
    case "add": {
      const n = name(body.name), d = endDate(body.end_date);
      const members = Array.isArray(body.member_ids) && body.member_ids.length ? ids(body.member_ids) : [];
      if (members.length) await existingUsers(members);
      const { data, error } = await service.from("events").insert({ name: n, end_date: d, created_by: me.id }).select("id").single();
      nameTaken(error);
      if (members.length)
        await service.from("event_members").insert(members.map((user_id) => ({ event_id: data!.id, user_id })));
      return json({ ok: true, id: data!.id });
    }

    case "edit": {
      const ev = await loadEvent(body.id);
      const { error } = await service.from("events").update({ name: name(body.name), end_date: endDate(body.end_date) }).eq("id", ev.id);
      nameTaken(error);
      return json({ ok: true });
    }

    case "remove": {
      const ev = await loadEvent(body.id);
      if (ev.shuffle) await requirePassword(me, body.password, "This event has been shuffled. Enter your password to remove it.");
      await service.from("events").delete().eq("id", ev.id); // members and draw cascade
      return json({ ok: true });
    }

    case "add_members":
    case "remove_members": {
      const ev = await loadEvent(body.id);
      if (ev.ended) throw new HttpError(400, "This event has ended, so its members can't change.");
      const list = ids(body.user_ids);
      if (ev.shuffle) await requirePassword(me, body.password, "This event has been shuffled. Enter your password to change its members.");
      if (body.action === "add_members") {
        await existingUsers(list);
        const { error } = await service.from("event_members")
          .upsert(list.map((user_id) => ({ event_id: ev.id, user_id })), { onConflict: "event_id,user_id", ignoreDuplicates: true });
        if (error) throw new HttpError(400, "Could not add the members.");
      } else {
        const { error } = await service.from("event_members").delete().eq("event_id", ev.id).in("user_id", list);
        if (error) throw new HttpError(400, "Could not remove the members.");
      }
      return json({ ok: true });
    }

    default:
      throw new HttpError(400, "Unknown action.");
  }
});
