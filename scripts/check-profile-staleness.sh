#!/usr/bin/env bash
# Check whether the CV still matches the manifest recorded when the profile
# was built.
#
#   bash scripts/check-profile-staleness.sh [--manifest profile/current-cv.md]
#
# CURRENT (exit 0), STALE (exit 1: the CV changed or is missing),
# INVALID manifest (exit 2).

. "$(dirname "$0")/lib.sh"
ROOT=$(repo_root)
manifest="$ROOT/profile/current-cv.md"
while [ $# -gt 0 ]; do
  case "$1" in
    --manifest)
      [ $# -ge 2 ] || { echo "usage: check-profile-staleness.sh [--manifest FILE]" >&2; exit 2; }
      manifest="$2"; shift 2 ;;
    *) echo "usage: check-profile-staleness.sh [--manifest FILE]" >&2; exit 2 ;;
  esac
done

fields=$(front_matter_dump "$manifest")
status=$?
case $status in
  5) echo "INVALID manifest: cannot read manifest $manifest"; exit 2 ;;
  3) echo "INVALID manifest: manifest must start with YAML front matter ('---')"; exit 2 ;;
  4) echo "INVALID manifest: manifest front matter is not closed"; exit 2 ;;
esac
field() { printf '%s\n' "$fields" | awk -F '\t' -v key="$1" '$1 == key { sub(/^[^\t]*\t/, ""); print; found = 1; exit } END { exit !found }'; }

source_path=$(field source_path) || { echo "INVALID manifest: 'source_path'"; exit 2; }
expected_hash=$(field sha256) || { echo "INVALID manifest: 'sha256'"; exit 2; }
expected_size=$(field size_bytes) || { echo "INVALID manifest: 'size_bytes'"; exit 2; }
case "$expected_size" in
  '' | *[!0-9]*) echo "INVALID manifest: size_bytes is not a whole number: $expected_size"; exit 2 ;;
esac
expected_hash=$(printf '%s' "$expected_hash" | tr 'A-F' 'a-f')

case "$source_path" in
  /*) source="$source_path" ;;
  *) source="$(cd "$(dirname "$manifest")/.." && pwd)/$source_path" ;;
esac
if [ ! -f "$source" ]; then
  echo "STALE: CV source is missing: $source"
  exit 1
fi

actual_size=$(file_size "$source")
actual_hash=$(sha256_of "$source")
problems=""
if [ "$actual_size" != "$expected_size" ]; then
  problems="size $actual_size bytes (expected $expected_size)"
fi
if [ "$actual_hash" != "$expected_hash" ]; then
  [ -n "$problems" ] && problems="$problems; "
  problems="${problems}sha256 $actual_hash (expected $expected_hash)"
fi
if [ -n "$problems" ]; then
  echo "STALE: CV source changed: $problems"
  exit 1
fi
echo "CURRENT: CV source matches manifest: $source"
exit 0
