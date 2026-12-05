#!/usr/bin/env bash
# Block word-for-word reuse between a draft and your earlier applications.
#
#   bash scripts/check-reuse.sh <draft> [--root DIR]... [--profile profile/profile.md] [--n 8]
#
# By default it compares against applications/ (what you have sent or
# drafted) and style/exemplars/ (your past writing).
#
# Exit codes:
#   0  CLEAR  no run of 8 consecutive words matches any earlier file
#   1  BLOCK  at least one run matches; the runs and files are listed
#   2  ERROR  a file could not be read, so the check cannot say CLEAR
#
# Only text files (.md .txt .markdown .csv .json .jsonl, or no extension)
# and .docx files are compared. Anything else, such as a PDF or an image,
# gets a "WARN skipped: <path>" line and does not change the exit code.
# Your name, address, contact lines and sign-off are ignored, because every
# letter shares them.

. "$(dirname "$0")/lib.sh"
ROOT=$(repo_root)

usage() {
  echo "usage: check-reuse.sh DRAFT [--root DIR]... [--profile FILE] [--n N]" >&2
  [ -n "$1" ] && echo "check-reuse.sh: error: $1" >&2
  exit 2
}
fail() {
  echo "ERROR: reuse check failed closed: $*" >&2
  exit 2
}

draft=""
roots=()
profile="$ROOT/profile/profile.md"
n=8
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || usage "--root needs a folder"; roots+=("$2"); shift 2 ;;
    --profile) [ $# -ge 2 ] || usage "--profile needs a file"; profile="$2"; shift 2 ;;
    --n) [ $# -ge 2 ] || usage "--n needs a number"; n="$2"; shift 2 ;;
    *) [ -z "$draft" ] || usage "unexpected argument: $1"; draft="$1"; shift ;;
  esac
done
[ -n "$draft" ] || usage "the draft is required"
case "$n" in '' | *[!0-9]*) usage "--n must be a whole number" ;; esac
[ "$n" -ge 1 ] || usage "--n must be at least 1"
[ -f "$draft" ] || usage "draft is not a readable file: $draft"
[ ${#roots[@]} -gt 0 ] || roots=("$ROOT/applications" "$ROOT/style/exemplars")

where=""
for root in "${roots[@]}"; do where="${where:+$where, }$root"; done

tmp=$(mktemp -d "${TMPDIR:-/tmp}/check-reuse.XXXXXX") || fail "cannot create a temporary folder"
trap 'rm -rf "$tmp"' EXIT

# kind_of NAME -> text | docx | other  (by extension; a leading dot is not one)
kind_of() {
  local base ext
  base="${1#"${1%%[!.]*}"}"
  case "$base" in
    *.*) ext=$(printf '%s' "${base##*.}" | tr 'A-Z' 'a-z') ;;
    *) ext="" ;;
  esac
  case "$ext" in
    '' | csv | json | jsonl | md | markdown | txt) echo text ;;
    docx) echo docx ;;
    *) echo other ;;
  esac
}

# load PATH OUTFILE: write the comparable text of PATH to OUTFILE, or fail closed.
load() {
  [ -r "$1" ] || fail "cannot read $1"
  case "$(kind_of "$(basename "$1")")" in
    text) cat "$1" > "$2" || fail "cannot read $1" ;;
    docx)
      docx_text "$1" > "$2"
      case $? in
        0) ;;
        3) fail "DOCX contains no extractable text: $1" ;;
        *) fail "cannot extract DOCX $1: not a readable Word file" ;;
      esac
      ;;
  esac
}

case "$(kind_of "$(basename "$draft")")" in
  other) fail "unsupported draft type: $draft (use .md, .txt or .docx)" ;;
esac
load "$draft" "$tmp/draft"
draft_real="$(cd "$(dirname "$draft")" && pwd -P)/$(basename "$draft")"

# Candidates: every file under each root, minus junk, metadata and the draft.
: > "$tmp/candidates"
for root in "${roots[@]}"; do
  [ -d "$root" ] || continue
  root_real=$(cd "$root" && pwd -P) || continue
  find -H "$root" \( -type f -o -type l \) -print 2>/dev/null \
    | ROOT_SHOWN="$root" ROOT_REAL="$root_real" DRAFT_REAL="$draft_real" LC_ALL=C awk '
        BEGIN {
          shown = ENVIRON["ROOT_SHOWN"]; real = ENVIRON["ROOT_REAL"]; draft = ENVIRON["DRAFT_REAL"]
          split(".ds_store .localized thumbs.db desktop.ini .gitkeep tracker.md inbox-queue.md story-usage.jsonl mail-log.jsonl readme.md", list, " ")
          for (i in list) skip[list[i]] = 1
        }
        {
          name = $0; sub(/.*\//, "", name); name = tolower(name)
          if ((name in skip) || substr(name, 1, 2) == "._") next
          if (real substr($0, length(shown) + 1) == draft) next
          print
        }' >> "$tmp/candidates"
done

: > "$tmp/list"
skipped=()
count=0
while IFS= read -r path; do
  [ -f "$path" ] || continue
  if [ "$(kind_of "$(basename "$path")")" = other ]; then
    skipped+=("$path")
    continue
  fi
  count=$((count + 1))
  load "$path" "$tmp/c$count"
  printf '%s\t%s\n' "$tmp/c$count" "$path" >> "$tmp/list"
done < <(LC_ALL=C sort -u "$tmp/candidates")

if [ -r "$profile" ]; then
  name=$(front_matter_value "$profile" name)
  address=$(front_matter_value "$profile" address)
else
  name=""
  address=""
fi

# The awk program: tokens with boilerplate removed, the draft's n-grams, then
# each candidate's n-grams that the draft shares. Prints "gram<TAB>path".
CR_DRAFT="$tmp/draft" CR_LIST="$tmp/list" CR_N="$n" CR_NAME="$name" CR_ADDRESS="$address" LC_ALL=C awk '
function fold(s,    i) {
  gsub(/\357\273\277/, "#", s)
  gsub(/\302\240|\341\232\200|\342\200[\200-\212]|\342\200\257|\342\201\237|\343\200\200/, " ", s)
  gsub(/\342\200\231/, "\047", s)
  gsub(/\302[\200-\237\241-\251\253-\261\264\266-\270\273\277]|\303\227|\303\267|\314[\200-\277]|\315[\200-\257]/, "#", s)
  gsub(/\342\200[\200-\277]|\342\201[\200-\257]|\342\202[\240-\277]|\342\203[\200-\217]|\342\204[\203\226\242]|\342\206[\220-\277]/, "#", s)
  gsub(/\342[\207-\220][\200-\277]|\342\221[\200-\237]|\342[\224-\235][\200-\277]|\342\236[\224-\277]|\342[\237-\257][\200-\277]|\342[\270\271][\200-\277]/, "#", s)
  gsub(/\343\200[\201-\277]|\357\270\217|\357\277[\270-\277]|\360\237[\200-\277][\200-\277]/, "#", s)
  if (index(s, "\303")) for (i = 1; i <= nup; i++) if (index(s, UP[i])) gsub(UP[i], LO[i], s)
  return s
}
function tokenize(s, t,    k) {
  k = 0
  while (match(s, /[a-z0-9\200-\377]+/)) { t[++k] = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH) }
  return k
}
function token_set(s, set,    t, k, i, c) {
  if (s ~ /[\200-\377]/) s = fold(s)
  k = tokenize(tolower(s), t)
  c = 0
  for (i = 1; i <= k; i++) if (!(t[i] in set)) { set[t[i]] = 1; c++ }
  return c
}
# Python CONTACT_RE in one left-to-right pass: at each position the first
# alternative that matches wins (email, http, www, linkedin, phone).
function strip_contacts(s,    out, best, blen) {
  out = ""
  while (1) {
    best = 0
    if (match(s, /[a-z0-9_\200-\377.+-]+@[a-z0-9_\200-\377.-]+\.[a-z][a-z]+[^a-z0-9_\200-\377]/)) { best = RSTART; blen = RLENGTH - 1 }
    if (match(s, /https?:\/\/[^ \t]+/) && (best == 0 || RSTART < best)) { best = RSTART; blen = RLENGTH }
    if (match(s, /www\.[^ \t]+/) && (best == 0 || RSTART < best)) { best = RSTART; blen = RLENGTH }
    if (match(s, /linkedin\.com\/[^ \t]+/) && (best == 0 || RSTART < best)) { best = RSTART; blen = RLENGTH }
    if (match(s, /\+?[0-9][0-9 \t().-][0-9 \t().-][0-9 \t().-][0-9 \t().-][0-9 \t().-][0-9 \t().-][0-9 \t().-][0-9 \t().-]*/) && (best == 0 || RSTART < best)) { best = RSTART; blen = RLENGTH }
    if (best == 0) break
    out = out substr(s, 1, best - 1)
    s = substr(s, best + blen)
  }
  return out s
}
function strip_labels(s,    out) {
  out = ""
  while (match(s, /[^a-z0-9_\200-\377](email|e-mail|phone|tel|telephone|mobile|linkedin)[ \t]*:[ \t]*/)) {
    out = out substr(s, 1, RSTART)
    s = "\001" substr(s, RSTART + RLENGTH)
  }
  s = out s
  gsub(/\001/, "", s)
  return s
}
function do_line(s,    residual, t, k, i, all, nonnum) {
  if (s ~ /[\200-\377]/) s = fold(s)
  s = tolower(s)
  sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s)
  if (s ~ /^(kind|best|warm|many)[ \t]+regards([^a-z0-9_\200-\377]|$)/ || s ~ /^yours[ \t]+(sincerely|faithfully)([^a-z0-9_\200-\377]|$)/) { insig = 1; return }
  if (insig) return
  residual = strip_labels(strip_contacts(" " s " "))
  k = tokenize(residual, t)
  if (k == 0) return
  if (name_n > 0 && k <= name_n) {
    all = 1
    for (i = 1; i <= k; i++) if (!(t[i] in NAME)) { all = 0; break }
    if (all) return
  }
  if (residual ~ /[^a-z0-9_\200-\377][a-z][a-z]?[0-9][a-z0-9]?[ \t]*[0-9][a-z][a-z][^a-z0-9_\200-\377]/) return
  if (addr_n > 0 && k <= 5) {
    all = 1; nonnum = 0
    for (i = 1; i <= k; i++) if (t[i] !~ /^[0-9]+$/) { nonnum++; if (!(t[i] in ADDR)) { all = 0; break } }
    if (all && nonnum > 0) return
  }
  for (i = 1; i <= k; i++) tok[++ntok] = t[i]
}
function read_tokens(path,    line, first, pieces, np, j) {
  ntok = 0; insig = 0; first = 1
  while ((getline line < path) > 0) {
    if (first) { if (substr(line, 1, 3) == "\357\273\277") line = substr(line, 4); first = 0 }
    gsub(/\302\205|\342\200\250|\342\200\251/, "\r", line)
    np = split(line, pieces, /[\r\v\f\034\035\036]/)
    for (j = 1; j <= np; j++) do_line(pieces[j])
  }
  close(path)
}
function gram(i,    g, j) {
  g = tok[i]
  for (j = 1; j < n; j++) g = g " " tok[i + j]
  return g
}
BEGIN {
  nup = 0
  for (c = 128; c <= 158; c++) if (c != 151) { nup++; UP[nup] = sprintf("\303%c", c); LO[nup] = sprintf("\303%c", c + 32) }
  n = ENVIRON["CR_N"] + 0
  name_n = token_set(ENVIRON["CR_NAME"], NAME)
  addr_n = token_set(ENVIRON["CR_ADDRESS"], ADDR)
  for (a in ADDR) if (a ~ /^[0-9]+$/) { delete ADDR[a]; addr_n-- }

  read_tokens(ENVIRON["CR_DRAFT"])
  for (i = 1; i + n - 1 <= ntok; i++) DRAFT[gram(i)] = 1

  list = ENVIRON["CR_LIST"]
  while ((getline entry < list) > 0) {
    tab = index(entry, "\t")
    read_tokens(substr(entry, 1, tab - 1))
    shown = substr(entry, tab + 1)
    split("", seen)
    for (i = 1; i + n - 1 <= ntok; i++) {
      g = gram(i)
      if ((g in DRAFT) && !(g in seen)) { seen[g] = 1; print g "\t" shown }
    }
  }
}' > "$tmp/matches" || fail "the comparison could not run"

if [ -s "$tmp/matches" ]; then
  runs=$(cut -f1 "$tmp/matches" | LC_ALL=C sort -u | wc -l | tr -d ' \t')
  echo "BLOCK: found $runs matching $n-word run(s) under $where"
  LC_ALL=C sort -s -t "$(printf '\t')" -k1,1 "$tmp/matches" | LC_ALL=C awk -F '\t' '
    $1 != last { print "  \047" $1 "\047"; last = $1 }
    { print "    " $2 }'
  status=1
else
  echo "CLEAR: no $n-word reuse matches under $where"
  status=0
fi
for path in ${skipped[@]+"${skipped[@]}"}; do
  echo "WARN skipped: $path"
done
exit $status
