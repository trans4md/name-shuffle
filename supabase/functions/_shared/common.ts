// Shared helpers for the Name Shuffle Edge Functions.
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.49.4";

export const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export class HttpError extends Error {
  constructor(public status: number, message: string) { super(message); }
}

export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

export const service: SupabaseClient = createClient(URL_, SERVICE, {
  auth: { persistSession: false, autoRefreshToken: false },
});
export const anonClient = () =>
  createClient(URL_, ANON, { auth: { persistSession: false, autoRefreshToken: false } });

export type Profile = {
  id: string; first_name: string; last_name: string; username: string;
  role: "User" | "Admin" | "Owner"; must_change_password: boolean;
};

/** Returns the signed-in caller's profile, and requires the Admin level or above (Admin or Owner). */
export async function requireAdmin(req: Request): Promise<Profile> {
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) throw new HttpError(401, "Please sign in.");
  const { data, error } = await service.auth.getUser(token);
  if (error || !data.user) throw new HttpError(401, "Your session has expired. Please sign in again.");
  const { data: p } = await service.from("profiles").select("*").eq("id", data.user.id).single();
  if (!p || (p.role !== "Admin" && p.role !== "Owner")) throw new HttpError(403, "Only Admins can do this.");
  return p as Profile;
}

/** Wraps a handler with CORS, JSON parsing and error responses. */
export function serve(handler: (req: Request, body: Record<string, unknown>) => Promise<Response>) {
  Deno.serve(async (req) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
    if (req.method !== "POST") return json({ error: "Use POST." }, 405);
    try {
      const body = await req.json().catch(() => ({}));
      return await handler(req, body);
    } catch (e) {
      if (e instanceof HttpError) return json({ error: e.message }, e.status);
      console.error(e);
      return json({ error: "Something went wrong. Please try again." }, 500);
    }
  });
}

export const fullName = (p: Pick<Profile, "first_name" | "last_name">) =>
  `${p.first_name} ${p.last_name}`.trim();

export const MIN_PASSWORD = 8;
export function checkPassword(pw: unknown): string {
  if (typeof pw !== "string" || pw.length < MIN_PASSWORD)
    throw new HttpError(400, `Passwords need at least ${MIN_PASSWORD} characters.`);
  return pw;
}

/** Usernames: 3–30 of a-z 0-9 . _ - (stored lowercase). */
export const USERNAME_RE = /^[a-z0-9._-]{3,30}$/;
export function checkUsername(v: unknown): string {
  const u = typeof v === "string" ? v.trim().toLowerCase() : "";
  if (!USERNAME_RE.test(u))
    throw new HttpError(400, "Usernames need 3–30 characters: letters, numbers, dots, dashes or underscores.");
  return u;
}
/** Supabase Auth needs an email-shaped id; .invalid is reserved and can never receive mail. */
export const authEmail = (username: string) => `${username}@users.invalid`;

/** Re-checks a user's password without touching their current session. */
export async function passwordIsCorrect(username: string, password: string): Promise<boolean> {
  const c = anonClient();
  const { error } = await c.auth.signInWithPassword({ email: authEmail(username), password });
  // Sign out only this temporary session ("local"); the default would sign the user out everywhere.
  if (!error) await c.auth.signOut({ scope: "local" }).catch(() => {});
  return !error;
}

export const isOwner = (p: Pick<Profile, "role">) => p.role === "Owner";
/** Admin and Owner accounts can be changed only by Owners (anyone can change their own password and name). */
export const isPrivileged = (p: Pick<Profile, "role">) => p.role === "Admin" || p.role === "Owner";

export async function ownerCount(): Promise<number> {
  const { count } = await service.from("profiles").select("id", { count: "exact", head: true }).eq("role", "Owner");
  return count ?? 0;
}

/** Requires the caller's password; throws a clear message when it is missing or wrong. */
export async function requirePassword(me: Profile, password: unknown, missing = "Enter your password.") {
  if (typeof password !== "string" || !password) throw new HttpError(400, missing);
  if (!(await passwordIsCorrect(me.username, password))) throw new HttpError(403, "That password is not correct.");
}

export type EventInfo = {
  id: string; name: string; end_date: string; ended: boolean;
  shuffle: { id: number; salt: string } | null; memberIds: string[];
};

/** Loads an event with its draw and members. With no id, uses the oldest event (for older app versions). */
export async function loadEvent(id: unknown): Promise<EventInfo> {
  let q = service.from("events").select("id, name, end_date");
  q = typeof id === "string" && id ? q.eq("id", id) : q.order("created_at").limit(1);
  const { data: rows, error } = await q;
  if (error) throw new HttpError(400, "That event no longer exists.");
  const e = rows?.[0];
  if (!e) throw new HttpError(404, "That event no longer exists.");
  const [{ data: ended }, { data: s }, { data: m }] = await Promise.all([
    service.rpc("event_ended", { p_end: e.end_date }),
    service.from("shuffles").select("id, salt").eq("event_id", e.id).maybeSingle(),
    service.from("event_members").select("user_id").eq("event_id", e.id),
  ]);
  return { ...e, ended: !!ended, shuffle: s ?? null, memberIds: (m ?? []).map((r) => r.user_id) };
}

export const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
