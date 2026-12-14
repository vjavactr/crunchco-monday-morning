#!/usr/bin/env bash
# Starts the SCO Workbench (https://github.com/intersystems-community/sco-workbench) next to SCO
# and loads the CrunchCo warehouse dashboard into it (dashboard/workbench-layout.json).
# Run scripts/install.sh first. Re-running it is safe.
set -euo pipefail
cd "$(dirname "$0")/.."

WB_REPO=https://github.com/intersystems-community/sco-workbench.git
# Release 1.1.0 (2026-12-02), the version the dashboard was built and tested with
WB_REF="${WB_REF:-2e003fbb2f98327d1b5c00f7d922e74fb4e9c4a8}"
WB_URL="${WB_URL:-http://localhost:3000}"

command -v docker >/dev/null || { echo "Docker is required."; exit 1; }
command -v git >/dev/null || { echo "git is required."; exit 1; }

echo "== Getting SCO Workbench ($WB_REF)"
[ -d sco-workbench/.git ] || git clone --quiet "$WB_REPO" sco-workbench
git -C sco-workbench fetch --quiet --depth 1 origin "$WB_REF"
git -C sco-workbench checkout --quiet FETCH_HEAD

# .env: Workbench defaults (SCO on host.docker.internal:52773, namespace SC) plus a fixed API
# token, so this script can load the dashboard through the Workbench API.
if [ ! -f sco-workbench/.env ]; then
  cp sco-workbench/.env.example sco-workbench/.env
fi
if ! grep -q '^WORKBENCH_API_TOKEN=' sco-workbench/.env; then
  printf '\nWORKBENCH_API_TOKEN=crunchco-%s\n' "$(date +%s)$RANDOM" >> sco-workbench/.env
fi
TOKEN=$(grep '^WORKBENCH_API_TOKEN=' sco-workbench/.env | tail -1 | cut -d= -f2-)

echo "== Building and starting the Workbench (the first build takes several minutes)"
(cd sco-workbench && docker compose up -d --build)

echo "== Waiting for the Workbench"
for i in $(seq 1 60); do
  code=$(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $TOKEN" "$WB_URL/api/dashboard/layout" || true)
  [ "$code" = "200" ] && break
  sleep 5
done
[ "$code" = "200" ] || { echo "The Workbench did not answer on $WB_URL (last HTTP code: $code)"; exit 1; }

echo "== Loading the CrunchCo dashboard"
code=$(curl -s -o /dev/null -w "%{http_code}" -X PUT -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" --data-binary @dashboard/workbench-layout.json "$WB_URL/api/dashboard/layout")
[ "$code" = "200" ] || { echo "Loading the dashboard failed (HTTP $code)"; exit 1; }

echo
echo "Done. Workbench dashboard: $WB_URL (open Dashboard in the menu)"
