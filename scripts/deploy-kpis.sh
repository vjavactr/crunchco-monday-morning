#!/usr/bin/env bash
# Creates or updates every Business KPI defined in kpi/*.json
# through the SCO KPI REST API (/api/{ns}/scbi/v1/kpi/definitions).
set -euo pipefail
cd "$(dirname "$0")/.."

SCO_USER="${SCO_USER:-superuser}"
SCO_PASSWORD="${SCO_PASSWORD:-SYS}"
SCO_NS="${SCO_NS:-SC}"
BASE_URL="${BASE_URL:-http://localhost:52773}"
API="$BASE_URL/api/$SCO_NS/scbi/v1/kpi/definitions"

for f in kpi/*.json; do
  name=$(basename "$f" .json)
  exists=$(curl -s -o /dev/null -w "%{http_code}" -u "$SCO_USER:$SCO_PASSWORD" "$API/$name")
  if [ "$exists" = "200" ]; then
    method=PUT; url="$API/$name"
  else
    method=POST; url="$API"
  fi
  code=$(curl -s -o /tmp/kpi-response.json -w "%{http_code}" -u "$SCO_USER:$SCO_PASSWORD" \
    -X "$method" -H "Content-Type: application/json" --data-binary "@$f" "$url")
  echo "  $method $name -> HTTP $code"
  case "$code" in 2*) ;; *) cat /tmp/kpi-response.json; echo ;; esac
done
