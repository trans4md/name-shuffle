# Name Shuffle

A small members app: username/password sign-in, user administration for Admins,
and a **Shuffle Names** draw. Members sign in to see the name they drew. No email is sent or stored.

## How it is built
- **Supabase** (free tier): sign-in, database, and four Edge Functions.
- **docs/**: the single-page app (static files), served by GitHub Pages.

| Part | What it does |
|---|---|
| `supabase/migrations/0001_init.sql` | Tables, row-level security, helper functions |
| `functions/admin-users` | Add User, Remove User, Change User Password, Set Privilege-Level, Edit name/username (Admins only) |
| `functions/events` | Add, edit and remove events; add and remove event members (Admins only) |
| `functions/shuffle` | Shuffle Names for one event: draw, verify, save (Admins only) |
| `functions/reveal-names` | Returns an event's real drawn names to an Admin who re-enters their password (no password once the event has ended) |
| `functions/_shared/draw.ts` | The draw: Fisher–Yates shuffle with a crypto RNG, reshuffled until nobody drew themselves, then independently verified |

## Security notes
- Supabase Auth needs an email-shaped id, so each username signs in as `username@users.invalid` (`.invalid` is reserved and can never receive mail).
- Passwords are stored only by Supabase Auth (bcrypt). Public sign-up is turned off: only Admins add users.
- Real drawn names are in a table the app cannot read. Admins see a salted SHA-256 hash (first 12 hex characters shown); the salt is secret and changes every shuffle.
- Members can read only their own drawn name. The database also refuses self-draws and duplicate draws.
- Each event has its own members and draw. An event ends after 11:59 PM US Central time on its end date: it can no longer be shuffled or have its members changed, and only its members can see it and who drew whom.
- Changing a shuffled event's members, removing a shuffled event, or removing a user who is in one needs the Admin's password.
- There is always at least one Admin: the last Admin can't be removed or demoted.
- New users, and users whose password an Admin changed, must choose their own password at next sign-in.

## Migrations
Run in order: `0001_init.sql`, `0002_grants.sql`, `0003_usernames_no_email.sql`, `0004_events.sql`, `0005_matches_members_only.sql`, `0006_admin_events.sql`.

## Environments
| | Live | Test |
|---|---|---|
| App | https://trans4md.github.io/name-shuffle/ | https://trans4md.github.io/name-shuffle/test/ (gold TEST label) |
| Branch | `main` | `test` |
| Supabase project | `name-shuffle` | `name-shuffle-test` |

`.github/workflows/pages.yml` publishes both: `main` at the site root and `test` under `/test/`.
`docs/config.js` picks the Supabase project from the address, so both branches share the same files.

## Publishing an update
1. Work on the `test` branch. Run `scripts/set-version.sh`, then commit and push `test`.
2. Run `scripts/deploy-backend.sh test`: it applies any new migrations to the test project
   (tracked in `ops.applied_migrations`) and deploys the Edge Functions.
3. Try the change in the test app.
4. When it's approved, promote it: `scripts/deploy-backend.sh live`, then fast-forward `main` to `test` and push.

Open apps check `docs/version.json` when they start or come back to the foreground, and reload themselves
past any cached copy when the version differs.
