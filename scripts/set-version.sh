#!/bin/bash
# Gives the app a new version number (YYYY.MM.DD.N, US Central date) before publishing.
# Open apps compare their version with docs/version.json and reload when it differs.
set -euo pipefail
cd "$(dirname "$0")/.."
today=$(TZ=America/Chicago date +%Y.%m.%d)
current=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' docs/version.json 2>/dev/null || true)
if [[ "$current" == "$today".* ]]; then n=$(( ${current##*.} + 1 )); else n=1; fi
version="$today.$n"
printf '{ "version": "%s" }\n' "$version" > docs/version.json
sed -i "s/^const APP_VERSION = '[^']*';/const APP_VERSION = '$version';/" docs/index.html
grep -q "^const APP_VERSION = '$version';" docs/index.html
echo "$version"
