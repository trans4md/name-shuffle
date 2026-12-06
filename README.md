# Name Shuffle

A small members app: username/password sign-in, user administration for Admins,
and a **Shuffle Names** draw. Members sign in to see the name they drew. No email is sent or stored.

## How it is built
- **Supabase** (free tier): sign-in, database, and three Edge Functions.
- **docs/**: the single-page app (static files), served by GitHub Pages.

| Part | What it does |
|---|---|
| `supabase/migrations/0001_init.sql` | Tables, row-level security, helper functions |
| `functions/admin-users` | Add User, Remove User, Change User Password, Set Privilege-Level, Edit name/username (Admins only) |
| `functions/shuffle` | Shuffle Names: draw, verify, save (Admins only) |
| `functions/reveal-names` | Returns real drawn names to an Admin who re-enters their password |
| `functions/_shared/draw.ts` | The draw: Fisher–Yates shuffle with a crypto RNG, reshuffled until nobody drew themselves, then independently verified |

## Security notes
- Supabase Auth needs an email-shaped id, so each username signs in as `username@users.invalid` (`.invalid` is reserved and can never receive mail).
- Passwords are stored only by Supabase Auth (bcrypt). Public sign-up is turned off: only Admins add users.
- Real drawn names are in a table the app cannot read. Admins see a salted SHA-256 hash (first 12 hex characters shown); the salt is secret and changes every shuffle.
- Members can read only their own drawn name. The database also refuses self-draws and duplicate draws.
- There is always at least one Admin: the last Admin can't be removed or demoted.
- New users, and users whose password an Admin changed, must choose their own password at next sign-in.

## Migrations
Run in order: `0001_init.sql`, `0002_grants.sql`, `0003_usernames_no_email.sql`, `0004_password_changed_at.sql`.
