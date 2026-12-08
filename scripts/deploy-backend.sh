#!/bin/bash
# Deploys the database and server to one environment:   scripts/deploy-backend.sh test|live
# 1. Applies each migration in supabase/migrations that this project hasn't had yet (recorded in ops.applied_migrations).
# 2. Deploys every Edge Function in supabase/functions.
# Needs a Supabase access token in SUPABASE_ACCESS_TOKEN. (In Claude's cloud sessions the network proxy supplies
# the real token; set SUPABASE_ACCESS_TOKEN to any value in the sbp_ + 40 characters format.)
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  test) REF="agnlvtestpelftascusk" ;;
  live) REF="qgzbdfcpssmgvlwcnibn" ;;
  *) echo "Usage: $0 test|live" >&2; exit 2 ;;
esac
: "${SUPABASE_ACCESS_TOKEN:?Set SUPABASE_ACCESS_TOKEN to a Supabase access token}"
export SUPABASE_ACCESS_TOKEN
sql() {
  python3 -c 'import json,sys; print(json.dumps({"query": sys.stdin.read()}))' |
    curl -sS --fail-with-body -X POST "https://api.supabase.com/v1/projects/$REF/database/query" \
      -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" -H 'Content-Type: application/json' --data @-
}
echo "== $1 ($REF)"
sql >/dev/null <<'SQL'
create schema if not exists ops;
revoke all on schema ops from public, anon, authenticated;
create table if not exists ops.applied_migrations (name text primary key, applied_at timestamptz not null default now());
SQL
applied=$(echo "select coalesce(json_agg(name), '[]'::json) as names from ops.applied_migrations" | sql)
for f in supabase/migrations/*.sql; do
  name=$(basename "$f")
  if grep -q "\"$name\"" <<<"$applied"; then continue; fi
  echo "Applying migration $name"
  { echo "begin;"; cat "$f"; echo; echo "insert into ops.applied_migrations (name) values ('$name');"; echo "commit;"; } | sql >/dev/null
done
for dir in supabase/functions/*/; do
  fn=$(basename "$dir"); [ "$fn" = "_shared" ] && continue
  echo "Deploying function $fn"
  npx -y supabase@latest functions deploy "$fn" --remote="$REF" --use-api --yes >/dev/null
done
echo "Done."
