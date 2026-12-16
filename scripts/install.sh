#!/usr/bin/env bash
# One-step install of CrunchCo Monday Morning, on Linux, macOS or Windows (Git Bash):
#   1. download the contest dataset (pinned commit, checked against dataset/SHA256SUMS)
#   2. start SCO Community Edition, the Web Gateway and the weather mock
#   3. wait until SCO answers, unexpire the default passwords
#   4. compile the CrunchCo classes, then CrunchCo.Setup.Installer: load both datasets, fit the zone
#      models (Embedded Python), plan the store orders, build the cubes, deploy the Business KPIs
#      (kpi/*.json), create the web applications, add the humidity pipeline to the SCO production
# Re-running it is safe: every step is idempotent. No sudo is needed when docker runs without it.
#
# bash scripts/install.sh --registry: steps 2 and 3 only, then scripts/install-ipm.sh --registry
# installs IPM and the package published on the community registry (pm.community.intersystems.com),
# which downloads the dataset itself. For a fresh clone: it tests the published package alone.
set -euo pipefail
cd "$(dirname "$0")/.."

REGISTRY=""
case "${1:-}" in
  "") ;;
  --registry) REGISTRY=1 ;;
  *) echo "Usage: bash scripts/install.sh [--registry]"; exit 1 ;;
esac

SCO_USER="${SCO_USER:-superuser}"
SCO_PASSWORD="${SCO_PASSWORD:-SYS}"
SCO_NS="${SCO_NS:-SC}"
BASE_URL="${BASE_URL:-http://localhost:52773}"

command -v docker >/dev/null || { echo "Docker is required."; exit 1; }
docker compose version >/dev/null 2>&1 || { echo "Docker Compose v2 is required (the 'docker compose' command)."; exit 1; }
command -v curl >/dev/null || { echo "curl is required."; exit 1; }

if [ -z "$REGISTRY" ]; then
  echo "== Dataset"
  bash scripts/fetch-dataset.sh
fi

echo "== Durable data folder"
# IRIS runs as irisowner (uid 51773) and keeps its data in ./external. On Linux a folder created by
# Docker belongs to root and IRIS could not write to it, so it is created here and handed to
# irisowner through the SCO image itself (no sudo). Docker Desktop (Windows, macOS) needs nothing.
mkdir -p external
if [ ! -d external/dur ]; then
  # MSYS_NO_PATHCONV: stops Git Bash on Windows from rewriting /external into a Windows path
  MSYS_NO_PATHCONV=1 docker compose run --rm --no-deps --user root --entrypoint chown sco -R 51773:51773 /external >/dev/null 2>&1 \
    || echo "  could not change the owner of ./external; on Linux run: sudo chown 51773:51773 external"
fi

echo "== Starting containers"
docker compose up -d

echo "== Waiting for the SCO container (the first start takes a few minutes)"
health=""
for i in $(seq 1 90); do
  health=$(docker inspect -f '{{.State.Health.Status}}' "$(docker compose ps -q sco)" 2>/dev/null || true)
  [ "$health" = "healthy" ] && break
  sleep 5
done
[ "$health" = "healthy" ] || { echo "The SCO container is not healthy (status: $health). See: docker compose logs sco"; exit 1; }

# A fresh instance forces a password change at first login (REST calls get HTTP 401 until then).
# This is a local demo instance: keep the default passwords and drop that requirement.
printf '%s\n' 'do ##class(Security.Users).UnExpireUserPasswords("*")' 'halt' \
  | docker compose exec -T sco iris session IRIS -U %SYS >/dev/null

echo "== Waiting for the SCO REST API"
code=""
for i in $(seq 1 60); do
  code=$(curl -s -o /dev/null -w "%{http_code}" -u "$SCO_USER:$SCO_PASSWORD" \
    "$BASE_URL/api/$SCO_NS/scdata/v1/backend-version" || true)
  [ "$code" = "200" ] && break
  sleep 10
done
[ "$code" = "200" ] || { echo "SCO did not answer on $BASE_URL (last HTTP code: $code)"; exit 1; }

if [ -n "$REGISTRY" ]; then
  exec bash scripts/install-ipm.sh --registry
fi

echo "== Compiling CrunchCo classes and loading data"
output=$(docker compose exec -T sco iris session IRIS -U "$SCO_NS" < scripts/install.script 2>&1 | tr -d '\000-\010\013\014\016-\037')
printf '%s\n' "$output" | grep -a -v -E '^\s*$|^(Node: sco|SC|%SYS)>?\s*$'
printf '%s\n' "$output" | grep -a -q "CRUNCHCO INSTALL OK" || { echo "The installation inside SCO failed, see the messages above."; exit 1; }

echo
echo "Done."
echo "  Monday Morning    : $BASE_URL/crunchco/index.html (user $SCO_USER)"
echo "  Management Portal : $BASE_URL/csp/sys/%25CSP.Portal.Home.zen?\$NAMESPACE=$SCO_NS"
echo "  API health check  : $BASE_URL/api/crunchco/v1/health"
echo "  API documentation : $BASE_URL/crunchco/docs.html (every REST application of $SCO_NS)"
echo "  Optional          : bash scripts/install-workbench.sh (SCO Workbench dashboard)"
