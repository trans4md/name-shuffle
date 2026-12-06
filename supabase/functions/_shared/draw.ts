// The draw itself: no Supabase or Deno APIs here, so it can be tested on its own.

/** Unbiased random integer in [0, n) from the platform's cryptographic RNG. */
export function randomInt(n: number): number {
  const buf = new Uint32Array(1);
  const limit = Math.floor(0x100000000 / n) * n;
  let x: number;
  do { crypto.getRandomValues(buf); x = buf[0]; } while (x >= limit);
  return x % n;
}

/** Fisher–Yates shuffle, in place. */
export function shuffle<T>(a: T[]): T[] {
  for (let i = a.length - 1; i > 0; i--) {
    const j = randomInt(i + 1);
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

/**
 * Assigns each id another id. Shuffles the whole list and, if anyone landed on
 * themselves, reshuffles from scratch until nobody does.
 */
export function drawNames(ids: string[], maxTries = 10000): Map<string, string> {
  if (ids.length < 2) throw new Error("At least 2 members are needed to shuffle.");
  if (new Set(ids).size !== ids.length) throw new Error("Member list has duplicates.");
  for (let t = 0; t < maxTries; t++) {
    const drawn = shuffle([...ids]);
    if (drawn.every((d, i) => d !== ids[i])) {
      const m = new Map(ids.map((id, i) => [id, drawn[i]]));
      const problems = verifyDraw(ids, m);
      if (problems.length === 0) return m;
    }
  }
  throw new Error("Could not produce a valid draw.");
}

/** Independent check: every member gives once, receives once, never themselves. */
export function verifyDraw(ids: string[], m: Map<string, string>): string[] {
  const problems: string[] = [];
  const members = new Set(ids);
  if (m.size !== ids.length) problems.push("Not every member was assigned a name.");
  const received = new Set<string>();
  for (const id of ids) {
    const r = m.get(id);
    if (r === undefined) problems.push(`${id} has no name.`);
    else {
      if (r === id) problems.push(`${id} drew themselves.`);
      if (!members.has(r)) problems.push(`${id} drew someone outside the group.`);
      if (received.has(r)) problems.push(`${r} was drawn more than once.`);
      received.add(r);
    }
  }
  if (received.size !== ids.length) problems.push("Not every name was drawn exactly once.");
  return problems;
}

/** Salted SHA-256 of a drawn name, shown to Admins in place of the name. */
export async function nameHash(salt: string, name: string): Promise<string> {
  const bytes = new TextEncoder().encode(`${salt}|${name}`);
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  return [...digest].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export function newSalt(): string {
  const b = new Uint8Array(32);
  crypto.getRandomValues(b);
  return [...b].map((x) => x.toString(16).padStart(2, "0")).join("");
}
