#!/usr/bin/env bash
# Load the fictional demo student so you can try /apply without your own CV.
#
#   bash scripts/load-demo.sh
#
# Copies examples/demo-student/ into profile/, style/, orgs/, applications/,
# prep/ and inbox/, and fills in the state lines in CLAUDE.md. It refuses
# (exit 2) if profile/ or inbox/ already holds your own files, so it can never
# overwrite your data. To start again from a clean copy, install the
# template again in a new folder.

. "$(dirname "$0")/lib.sh"
ROOT=$(repo_root)
DEMO="$ROOT/examples/demo-student"

[ -d "$DEMO" ] || { echo "ERROR: demo folder not found: $DEMO" >&2; exit 2; }

has_own_files() {
  [ -d "$1" ] || return 1
  [ -n "$(find "$1" -type f ! -iname readme.md ! -iname .gitkeep ! -iname .ds_store 2>/dev/null | head -n 1)" ]
}
for name in profile inbox; do
  if has_own_files "$ROOT/$name"; then
    echo "refusing: $name/ already has files. The demo would mix with your own data." >&2
    echo "Move your files out of $name/ first, or try the demo in a fresh copy of the template." >&2
    exit 2
  fi
done

cycles=()
for dir in "$DEMO"/applications/*/; do
  [ -d "$dir" ] && cycles+=("$(basename "$dir")")
done
if [ ${#cycles[@]} -ne 1 ]; then
  echo "ERROR: expected one cycle folder in $DEMO/applications, found ${#cycles[@]}" >&2
  exit 2
fi
cycle="${cycles[0]}"
season="not set (run /start)"
case "$cycle" in
  [0-9][0-9][0-9][0-9]*) season="$(( ${cycle:0:4} - 1 ))-08-01" ;;
esac

for name in profile style orgs applications prep inbox; do
  if [ -d "$DEMO/$name" ]; then
    mkdir -p "$ROOT/$name"
    cp -R "$DEMO/$name/." "$ROOT/$name/" || { echo "ERROR: could not copy $name/" >&2; exit 2; }
  fi
done

scope=""
[ -f "$DEMO/scope.txt" ] && scope=$(sed "1s/^$(printf '\357\273\277')//" "$DEMO/scope.txt" | tr -d '\r')
claude_md="$ROOT/CLAUDE.md"
updated=$(CYCLE="$cycle" SEASON="$season" SCOPE="$scope" awk '
  {
    cr = sub(/\r$/, "")
    eol = cr ? "\r" : ""
    if ($0 ~ /^\*\*Active cycle:\*\* /) $0 = "**Active cycle:** `" ENVIRON["CYCLE"] "`"
    else if ($0 ~ /^\*\*Season start:\*\* /) $0 = "**Season start:** `" ENVIRON["SEASON"] "`"
    else if ($0 ~ /^\*\*Gmail:\*\* /) $0 = "**Gmail:** `skipped (demo student)`"
    if (ENVIRON["SCOPE"] != "") {
      if (state == 0 && $0 == "## What counts as an application") { state = 1 }
      else if (state == 1 && $0 == "") { state = 2 }
      else if (state == 2 && $0 != "") {
        scope = ENVIRON["SCOPE"]
        if (eol != "") gsub(/\n/, "\r\n", scope)
        print scope eol
        state = 3
        next
      }
      else if (state == 3) { if ($0 == "") state = 4; else next }
    }
    print $0 eol
  }' "$claude_md") || { echo "ERROR: could not update CLAUDE.md" >&2; exit 2; }
printf '%s\n' "$updated" > "$claude_md"

echo "Loaded the demo student (fictional). Active cycle: $cycle."
echo "Next, try:  /apply 200-word answer to \"Why do you want to join Corrin Rail's graduate scheme?\" for Corrin Rail"
exit 0
