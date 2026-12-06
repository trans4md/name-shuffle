// User administration for Admins: add, remove, set password, set privilege level, edit name/username.
import {
  adminCount, authEmail, checkPassword, checkUsername, HttpError, json, requireAdmin, requirePassword, serve, service,
} from "../_shared/common.ts";

const str = (v: unknown, label: string) => {
  if (typeof v !== "string" || !v.trim()) throw new HttpError(400, `${label} is required.`);
  return v.trim();
};
const role = (v: unknown) => {
  if (v !== "User" && v !== "Admin") throw new HttpError(400, "Privilege level must be User or Admin.");
  return v;
};

async function target(id: unknown) {
  const { data } = await service.from("profiles").select("*").eq("id", str(id, "User")).single();
  if (!data) throw new HttpError(404, "That user no longer exists.");
  return data;
}

async function usernameTaken(username: string, exceptId?: string) {
  const { data } = await service.from("profiles").select("id").eq("username", username).maybeSingle();
  return !!data && data.id !== exceptId;
}

serve(async (req, body) => {
  const me = await requireAdmin(req);

  switch (body.action) {
    case "add": {
      const first_name = str(body.first_name, "First name");
      const last_name = str(body.last_name, "Last name");
      const username = checkUsername(body.username);
      const password = checkPassword(body.password);
      const level = body.role === undefined ? "User" : role(body.role); // new users default to User
      if (await usernameTaken(username)) throw new HttpError(409, "That username is already taken.");

      const { data, error } = await service.auth.admin.createUser({
        email: authEmail(username), password, email_confirm: true,
      });
      if (error || !data.user) throw new HttpError(400, error?.message ?? "Could not create the user.");
      const { error: pErr } = await service.from("profiles").insert({
        id: data.user.id, first_name, last_name, username, role: level, must_change_password: true,
      });
      if (pErr) {
        await service.auth.admin.deleteUser(data.user.id);
        throw new HttpError(400, "Could not save the user's details.");
      }
      return json({ ok: true, id: data.user.id });
    }

    case "remove": {
      const t = await target(body.id);
      if (t.role === "Admin" && (await adminCount()) <= 1)
        throw new HttpError(400, "You can't remove the last Admin.");
      // Removing someone who is in a shuffled event changes that event's group: password required.
      const { data: m } = await service.from("event_members").select("event_id").eq("user_id", t.id);
      const evIds = (m ?? []).map((r) => r.event_id);
      if (evIds.length) {
        const { count } = await service.from("shuffles").select("id", { count: "exact", head: true }).in("event_id", evIds);
        if (count) await requirePassword(me, body.password, "This user is in a shuffled event. Enter your password to remove them.");
      }
      const { error } = await service.auth.admin.deleteUser(t.id); // profile row cascades
      if (error) throw new HttpError(400, error.message);
      return json({ ok: true });
    }

    case "set_password": {
      const t = await target(body.id);
      const password = checkPassword(body.password);
      const { error } = await service.auth.admin.updateUserById(t.id, { password });
      if (error) throw new HttpError(400, error.message);
      // Someone else's password set by an Admin: they choose their own at next sign-in.
      await service.from("profiles").update({ must_change_password: t.id !== me.id }).eq("id", t.id);
      return json({ ok: true });
    }

    case "edit": {
      const t = await target(body.id);
      const first_name = str(body.first_name, "First name");
      const last_name = str(body.last_name, "Last name");
      const username = checkUsername(body.username);
      if (username !== t.username) {
        if (await usernameTaken(username, t.id)) throw new HttpError(409, "That username is already taken.");
        const { error } = await service.auth.admin.updateUserById(t.id, { email: authEmail(username), email_confirm: true });
        if (error) throw new HttpError(400, "Could not change the username.");
      }
      await service.from("profiles").update({ first_name, last_name, username }).eq("id", t.id);
      return json({ ok: true });
    }

    case "set_role": {
      const t = await target(body.id);
      const level = role(body.role);
      if (t.role === "Admin" && level === "User" && (await adminCount()) <= 1)
        throw new HttpError(400, "There must always be at least one Admin.");
      await service.from("profiles").update({ role: level }).eq("id", t.id);
      return json({ ok: true });
    }

    default:
      throw new HttpError(400, "Unknown action.");
  }
});
