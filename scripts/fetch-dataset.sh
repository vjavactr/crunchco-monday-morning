#!/usr/bin/env bash
# Downloads the CrunchCo contest dataset into dataset/ from the contest setup repository, at a
# pinned commit, and checks every file against dataset/SHA256SUMS. Files already present and valid
# are kept, so it can be re-run safely.
set -euo pipefail
cd "$(dirname "$0")/../dataset"

REPO="${DATASET_REPO:-isc-chlangle/sc-developer-contest-setup}"
# Commit of 2026-11-23, the dataset published for the contest
REF="${DATASET_REF:-90f15b90705043aab2cd79092db925acc3604a62}"
BASE="https://raw.githubusercontent.com/$REPO/$REF/dataset"

if command -v sha256sum >/dev/null; then SHA="sha256sum"; else SHA="shasum -a 256"; fi

checksum_ok() {
  local file="$1" expected
  expected=$(grep " [* ]\?$file\$" SHA256SUMS | cut -d' ' -f1)
  [ -f "$file" ] && [ "$($SHA "$file" | cut -d' ' -f1)" = "$expected" ]
}

downloaded=0
while read -r _ file; do
  file="${file#\*}"
  if checksum_ok "$file"; then continue; fi
  curl -fsSL -o "$file.part" "$BASE/$file"
  mv "$file.part" "$file"
  checksum_ok "$file" || { echo "Checksum mismatch for $file (downloaded from $BASE)"; exit 1; }
  downloaded=$((downloaded + 1))
done < SHA256SUMS

echo "  dataset: $(wc -l < SHA256SUMS | tr -d ' ') files ready ($downloaded downloaded from $REPO@${REF:0:7})"
