#!/usr/bin/env bash
# Load the fictional demo student so you can try /apply without your own CV.
#
#   bash scripts/load-demo.sh
#
# Copies examples/demo-student/ into profile/, style/, orgs/, applications/,
# prep/ and inbox/, and fills in the state lines in CLAUDE.md. It refuses
# (exit 2) if any of those folders already holds your own files, or if /start
# has already filled in a state line in CLAUDE.md, so it does not overwrite
# your data. A folder with the demo loaded stays a demo: for your own
# applications, install the template again in a new folder.

. "$(dirname "$0")/lib.sh"
ROOT=$(repo_root)
DEMO="$ROOT/examples/demo-student"

[ -d "$DEMO" ] || { echo "ERROR: demo folder not found: $DEMO" >&2; exit 2; }

# The state lines first. /start may have saved a Gmail address or a cycle
# before any file exists, and a loaded demo says so here.
state=$(grep -E '^\*\*(Active cycle|Gmail):\*\* ' "$ROOT/CLAUDE.md" 2>/dev/null)
case "$state" in
  *"demo student"*)
    echo "refusing: the demo student is already loaded in this folder." >&2
    echo "Try /apply, or install a fresh copy of the template in a new folder for your own applications." >&2
    exit 2 ;;
esac
if printf '%s\n' "$state" | grep -v '^$' | grep -qv 'not set'; then
  echo "refusing: setup has already started in this folder (CLAUDE.md holds your Gmail or cycle). The demo would replace it." >&2
  echo "Try the demo in a fresh copy of the template: install it again in a new folder." >&2
  exit 2
fi

# Every folder the demo copies into. Placeholders and the registry file do not
# count as yours; symlinks do, and a symlinked folder is looked inside.
has_own_files() {
  [ -d "$1" ] || return 1
  [ -n "$(find -H "$1" \( -type f -o -type l \) ! -iname readme.md ! -iname .gitkeep ! -iname .ds_store ! -name _registry.md 2>/dev/null | head -n 1)" ]
}
refuse_folder() {
  echo "refusing: $1/ already has files. The demo would mix with your own data." >&2
  echo "Move your files out of $1/ first, or try the demo in a fresh copy of the template." >&2
  exit 2
}
for name in profile inbox applications style orgs prep; do
  if has_own_files "$ROOT/$name"; then refuse_folder "$name"; fi
done
# A registry with rows in it is yours too: any table line after the |---| line.
if awk '/^[ \t]*\|[ \t]*-/ { sep = 1; next } sep && /^[ \t]*\|/ { found = 1 } END { exit !found }' \
  "$ROOT/orgs/_registry.md" 2>/dev/null; then refuse_folder orgs; fi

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
echo "This folder is now the demo. For your own applications, install a fresh copy of the template in a new folder."
echo "Next, try:  /apply 200-word answer to \"Why do you want to join Corrin Rail's graduate scheme?\" for Corrin Rail"
exit 0
