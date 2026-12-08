#!/usr/bin/env bash
# Validate ETYPE:BEGIN/END markers are paired.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

begin_file="$(mktemp)"
end_file="$(mktemp)"
trap 'rm -f "$begin_file" "$end_file"' EXIT

rg -o --no-filename 'ETYPE:BEGIN\s+\S+' -g '!docs/etype/**' -g '!scripts/etype/**' \
  | awk '{print $2}' | sort -u >"$begin_file" || true
rg -o --no-filename 'ETYPE:END\s+\S+' -g '!docs/etype/**' -g '!scripts/etype/**' \
  | awk '{print $2}' | sort -u >"$end_file" || true

if [[ ! -s "$begin_file" && ! -s "$end_file" ]]; then
  echo "OK: no ETYPE hooks in source yet."
  exit 0
fi

fail=0
while read -r id; do
  [[ -z "$id" ]] && continue
  if ! grep -qxF "$id" "$end_file"; then
    echo "ERROR: BEGIN without END: $id"
    fail=1
  fi
done <"$begin_file"

while read -r id; do
  [[ -z "$id" ]] && continue
  if ! grep -qxF "$id" "$begin_file"; then
    echo "ERROR: END without BEGIN: $id"
    fail=1
  fi
done <"$end_file"

if [[ "$fail" -ne 0 ]]; then
  exit 1
fi

echo "OK: ETYPE markers paired:"
cat "$begin_file"
exit 0
