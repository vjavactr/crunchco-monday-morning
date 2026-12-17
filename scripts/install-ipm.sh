#!/usr/bin/env bash
# Installs IPM (InterSystems Package Manager) in the running SCO container, then installs this
# repository with IPM. Run scripts/install.sh first.
# With --registry (what scripts/install.sh --registry runs): installs the package published on the
# community registry instead of this repository, with zpm "install crunchco-monday-morning".
#   1. download the IPM release (pinned version, checked against its SHA-256)
#   2. install it in %SYS and enable it in every namespace with the community registry
#      ("enable -community"). The SCO image keeps the data of the IPM that built it but not its
#      code; IPM installed in the SC namespace only does not work on this image.
#   3. zpm "load /opt/crunchco": IPM compiles the CrunchCo classes, copies the files of
#      module.xml and runs CrunchCo.Setup.Installer
# Re-running it is safe: the IPM installer skips a version already installed.
set -euo pipefail
cd "$(dirname "$0")/.."

MODULE_CMD='zpm "load /opt/crunchco -v"'
MODULE_FROM="this repository"
case "${1:-}" in
  "") ;;
  --registry) MODULE_CMD='zpm "install crunchco-monday-morning -v"'; MODULE_FROM="the community registry" ;;
  *) echo "Usage: bash scripts/install-ipm.sh [--registry]"; exit 1 ;;
esac

IPM_VERSION="0.10.11"
IPM_SHA256="9dcb6a893183e70ad4d128921ef356adece9994c0773bef595de541e7e9599a4"
IPM_URL="https://github.com/intersystems/ipm/releases/download/v$IPM_VERSION/zpm-$IPM_VERSION.xml"
SCO_NS="${SCO_NS:-SC}"
BASE_URL="${BASE_URL:-http://localhost:52773}"
SCO_USER="${SCO_USER:-superuser}"
SCO_PASSWORD="${SCO_PASSWORD:-SYS}"

sha256() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}
# Runs an IRIS terminal script read from stdin and prints its output without colours and control
# characters (the ESC character is built with printf: BSD sed on macOS does not know \x1b)
ESC="$(printf '\033')"
iris_script() {
  docker compose exec -T sco iris session IRIS -U "$1" 2>&1 | sed "s/$ESC\[[0-9;]*m//g" | tr -d '\000-\010\013\014\016-\037'
}

docker compose ps --status running --services 2>/dev/null | grep -qx sco \
  || { echo "The SCO container is not running: run scripts/install.sh first."; exit 1; }

echo "== Downloading IPM $IPM_VERSION"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL -o "$tmp/zpm.xml" "$IPM_URL"
[ "$(sha256 "$tmp/zpm.xml")" = "$IPM_SHA256" ] || { echo "Checksum mismatch for $IPM_URL"; exit 1; }
# Through stdin rather than docker cp: no path conversion in Git Bash, and the file belongs to IRIS
docker compose exec -T sco sh -c 'cat > /tmp/crunchco-zpm.xml' < "$tmp/zpm.xml"

echo "== Installing IPM in %SYS, enabled in every namespace with the community registry"
output=$(iris_script %SYS <<'EOF'
set sc = $system.OBJ.Load("/tmp/crunchco-zpm.xml", "ck-d")
if 'sc do $system.Status.DisplayError(sc) halt
zpm "enable -community"
write !, $select(##class(%Dictionary.CompiledClass).%ExistsId("%IPM.Main"): "IPM READY", 1: "IPM MISSING"), !
halt
EOF
)
docker compose exec -T sco sh -c 'rm -f /tmp/crunchco-zpm.xml'
printf '%s\n' "$output" | grep -a -E 'zpm|ERROR|Installed In|IPM (READY|MISSING)' | grep -a -v -E 'WARNING|RUNNING'
printf '%s\n' "$output" | grep -a -q "IPM READY" || { echo "IPM could not be installed, see the messages above."; exit 1; }

echo "== Installing crunchco-monday-morning with IPM, from $MODULE_FROM"
output=$( { printf '%s\n' "$MODULE_CMD"; cat <<'EOF'
zpm "list"
write !, $select(##class(%IPM.Storage.Module).NameExists("crunchco-monday-morning"): "CRUNCHCO IPM OK", 1: "CRUNCHCO IPM FAILED"), !
halt
EOF
} | iris_script "$SCO_NS")
printf '%s\n' "$output" | grep -a -v -E '^\s*$|^Node: |^(SC|%SYS)>?\s*$|^(Compiling|Loading file|Load of|Load (started|finished))|rows -> |headers not loaded'
printf '%s\n' "$output" | grep -a -q "CRUNCHCO IPM OK" || { echo "The IPM installation failed, see the messages above."; exit 1; }

echo
echo "Done. Check it:"
echo "  zpm \"list\" (above) shows crunchco-monday-morning 1.0.2"
echo "  curl -u $SCO_USER:$SCO_PASSWORD $BASE_URL/api/crunchco/v1/health"
echo "  unit tests: docker compose exec -it sco iris session IRIS -U $SCO_NS, then zpm \"crunchco-monday-morning test\""
