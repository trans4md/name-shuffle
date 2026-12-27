# Name Shuffle

A small members app: username/password sign-in, account administration for Admins,
and a **Shuffle Names** draw. Members sign in to see the name they drew. No email is sent or stored.

## How it is built
- **Supabase** (free tier): sign-in, database, and four Edge Functions.
- **docs/**: the single-page app (static files), served by GitHub Pages.

| Part | What it does |
|---|---|
| `supabase/migrations/0001_init.sql` | Tables, row-level security, helper functions |
| `functions/admin-users` | Add Account, Remove Account, change an account's password, Set Privilege-Level, Edit name/username (Admins only) |
| `functions/events` | Add, edit and remove events; add and remove event members (Admins only) |
| `functions/shuffle` | Shuffle Names for one event: draw, verify, save (Admins only) |
| `functions/reveal-names` | Returns an event's real drawn names to an Admin who re-enters their password (no password once the event has ended) |
| `functions/_shared/draw.ts` | The draw: Fisher–Yates shuffle with a crypto RNG, reshuffled until nobody drew themselves, then independently verified |

## Security notes
- Supabase Auth needs an email-shaped id, so each username signs in as `username@users.invalid` (`.invalid` is reserved and can never receive mail).
- Passwords are stored only by Supabase Auth (bcrypt). Public sign-up is turned off: only Admins add accounts.
- Real drawn names are in a table the app cannot read. Admins see a salted SHA-256 hash (first 12 hex characters shown); the salt is secret and changes every shuffle.
- Members can read only their own drawn name. The database also refuses self-draws and duplicate draws.
- Each event has its own members and draw. An event ends after 11:59 PM US Central time on its end date: it can no longer be shuffled or have its members changed, and only its members can see it and who drew whom.
- Events can have an optional gift theme (up to 100 characters) and price limit (whole dollars), shown to members on the event's card.
- Changing a shuffled event's members, gift theme or price limit, removing a shuffled event, or removing the account of someone who is in one needs the Admin's password.
- Privilege levels are User, Admin and Owner. Admins manage User accounts and events; only Owners manage Admin and Owner accounts and change levels. There is always at least one Owner.
- The Accounts tab shows when each account was last active (last sign-in or the app's last check-in with the server, in Central time); only Admins and Owners can see it.
- New accounts, and accounts whose password an Admin changed, must choose their own password at next sign-in.

## Migrations
Run in order: `0001_init.sql`, `0002_grants.sql`, `0003_usernames_no_email.sql`, `0004_events.sql`, `0005_matches_members_only.sql`, `0006_admin_events.sql`, `0007_owner.sql`, `0008_matches_is_me.sql`, `0009_matches_receiver_is_me.sql`, `0010_gift_details.sql`, `0011_admin_last_active.sql`.

## Keep-awake and backups
- `.github/workflows/keep-awake.yml` runs Mondays and Thursdays. It makes one small database request so the free
  Supabase project doesn't pause, and keeps GitHub from switching the scheduled jobs off after 60 quiet days.
  If the database can't be reached, the run fails and GitHub emails you.
- `.github/workflows/backup.yml` runs Sundays. It backs up the app's data and logins, encrypts the file with your
  passphrase, and keeps it on the run (Actions → Weekly backup → a run → Artifacts) for 90 days.
  Anyone signed in to GitHub can download files from a public repository's runs, which is why the backup is encrypted.

Setup (once), in GitHub: Settings → Secrets and variables → Actions → New repository secret:
1. `SUPABASE_DB_URL`: in Supabase, open the project, choose **Connect**, and copy the **Session pooler** connection
   string. Put the database password where it says `[YOUR-PASSWORD]`. If you don't know it, reset it under
   Project Settings → Database; the app doesn't use it, so resetting it changes nothing for users.
2. `BACKUP_PASSPHRASE`: a long passphrase (16+ characters) that you also keep in your password manager.
   Without it a backup can't be opened.

Then test it: Actions → Weekly backup → Run workflow.

To open a backup: download and unzip the artifact, then `gpg -d name-shuffle-backup-DATE.tar.gz.gpg | tar xz`
gives `app.sql` and `logins.sql`. To restore into a Supabase project, load `logins.sql` first, then `app.sql`.

## Publishing an update
1. Run `scripts/set-version.sh`, then commit and push `main`. `.github/workflows/pages.yml` publishes the `docs` folder.
2. If the database or server changed, run `scripts/deploy-backend.sh live`: it applies any new migrations
   (tracked in `ops.applied_migrations`) and deploys the Edge Functions.

Open apps check `docs/version.json` when they start or come back to the foreground, and reload themselves
past any cached copy when the version differs.
