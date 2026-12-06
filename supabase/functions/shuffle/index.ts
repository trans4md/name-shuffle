// Shuffle Names (Admins only, password required): draws, verifies and saves. Members see their own name when they sign in.
import { fullName, HttpError, json, passwordIsCorrect, requireAdmin, serve, service } from "../_shared/common.ts";
import { drawNames, nameHash, newSalt, verifyDraw } from "../_shared/draw.ts";

serve(async (req, body) => {
  const me = await requireAdmin(req);

  // The Admin must re-enter their password to shuffle.
  if (typeof body.password !== "string" || !body.password)
    throw new HttpError(400, "Enter your password to shuffle.");
  if (!(await passwordIsCorrect(me.username, body.password)))
    throw new HttpError(403, "That password is not correct.");

  // 1. Array of all users.
  const { data: members, error } = await service.from("profiles").select("id, first_name, last_name");
  if (error) throw error;
  if (!members || members.length < 2) throw new HttpError(400, "At least 2 members are needed to shuffle.");
  const ids = members.map((m) => m.id);
  const byId = new Map(members.map((m) => [m.id, m]));

  // 2. Shuffle, reshuffling until nobody has drawn themselves, then verify independently.
  let draw: Map<string, string>;
  try { draw = drawNames(ids); } catch (e) { throw new HttpError(500, (e as Error).message); }
  if (verifyDraw(ids, draw).length) throw new HttpError(500, "The draw failed its check, so nothing was saved.");

  // 3. Save in one transaction; the database also refuses self-draws and duplicates.
  const salt = newSalt();
  const rows = await Promise.all(ids.map(async (giver) => {
    const receiver = draw.get(giver)!;
    const receiver_name = fullName(byId.get(receiver)!);
    return { giver, receiver, receiver_name, receiver_hash: await nameHash(salt, receiver_name) };
  }));
  const { error: saveErr } = await service.rpc("save_shuffle", { p_created_by: me.id, p_salt: salt, p_rows: rows });
  if (saveErr) { console.error(saveErr); throw new HttpError(500, "Could not save the draw."); }

  return json({ shuffled: ids.length, verified: true });
});
