// Returns the real drawn names to an Admin who re-enters their password.
import { HttpError, json, passwordIsCorrect, requireAdmin, serve, service } from "../_shared/common.ts";

serve(async (req, body) => {
  const me = await requireAdmin(req);
  if (typeof body.password !== "string" || !body.password)
    throw new HttpError(400, "Enter your password.");
  if (!(await passwordIsCorrect(me.username, body.password)))
    throw new HttpError(403, "That password is not correct.");

  const { data, error } = await service.from("assignments").select("giver, receiver_name");
  if (error) throw error;
  return json({ names: data ?? [] });
});
