# Shared helpers for the bash scripts. Source it:  . "$(dirname "$0")/lib.sh"
# Works with bash 3.2 and the BSD tools on macOS, and with GNU tools on Linux.

LIB_BOM=$(printf '\357\273\277')

# front_matter_dump FILE
# Prints "key<TAB>value" for each `key: value` line in the YAML front matter.
# Strips a UTF-8 BOM, CR line endings and matching quotes around values.
# Exit 0 = block found and closed, 3 = no front matter, 4 = block not closed,
# 5 = file unreadable.
front_matter_dump() {
  [ -r "$1" ] || return 5
  awk -v bom="$LIB_BOM" '
    { sub(/\r$/, "") }
    NR == 1 {
      if (substr($0, 1, 3) == bom) $0 = substr($0, 4)
      if ($0 ~ /^[ \t]*---[ \t]*$/) { inside = 1; next }
      exit 3
    }
    inside && $0 ~ /^[ \t]*---[ \t]*$/ { closed = 1; exit 0 }
    inside {
      line = $0
      if (line ~ /^[ \t]*$/ || line ~ /^[ \t]*#/) next
      i = index(line, ":")
      if (i == 0) next
      key = substr(line, 1, i - 1); value = substr(line, i + 1)
      gsub(/^[ \t]+|[ \t]+$/, "", key); gsub(/^[ \t]+|[ \t]+$/, "", value)
      if (length(value) >= 2) {
        first = substr(value, 1, 1); last = substr(value, length(value), 1)
        if (first == last && (first == "\"" || first == "\047")) value = substr(value, 2, length(value) - 2)
      }
      printf "%s\t%s\n", key, value
    }
    END { if (NR == 0) exit 3; if (inside && !closed) exit 4 }
  ' "$1"
}

# front_matter_value FILE KEY -> the value, or nothing.
front_matter_value() {
  front_matter_dump "$1" 2>/dev/null | awk -F '\t' -v key="$2" '$1 == key { sub(/^[^\t]*\t/, ""); print; exit }'
  return 0
}

# sha256_of FILE -> 64 lowercase hex characters.
sha256_of() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{ print tolower($1) }'
  else
    sha256sum "$1" | awk '{ print tolower($1) }'
  fi
}

# file_size FILE -> size in bytes.
file_size() {
  wc -c < "$1" | tr -d ' \t'
}

# The awk program shared by docx_text: reads Word XML split on "<" and prints
# the text of <w:t> elements, a newline per paragraph end, and a space per tab
# or line break. Decodes XML entities.
LIB_DOCX_AWK='
function utf8(n) {
  if (n < 128) return sprintf("%c", n)
  if (n < 2048) return sprintf("%c%c", 192 + int(n / 64), 128 + n % 64)
  if (n < 65536) return sprintf("%c%c%c", 224 + int(n / 4096), 128 + int(n / 64) % 64, 128 + n % 64)
  return sprintf("%c%c%c%c", 240 + int(n / 262144), 128 + int(n / 4096) % 64, 128 + int(n / 64) % 64, 128 + n % 64)
}
function hexval(h,    i, c, v) {
  v = 0; h = tolower(h)
  for (i = 1; i <= length(h); i++) { c = index("0123456789abcdef", substr(h, i, 1)); v = v * 16 + c - 1 }
  return v
}
function decode(s,    out, m, ent, code) {
  out = ""
  while (match(s, /&#[0-9]+;|&#[xX][0-9a-fA-F]+;|&(lt|gt|quot|apos|amp);/)) {
    ent = substr(s, RSTART, RLENGTH)
    out = out substr(s, 1, RSTART - 1)
    if (ent == "&lt;") out = out "<"
    else if (ent == "&gt;") out = out ">"
    else if (ent == "&quot;") out = out "\""
    else if (ent == "&apos;") out = out "\047"
    else if (ent == "&amp;") out = out "&"
    else if (ent ~ /^&#[xX]/) out = out utf8(hexval(substr(ent, 4, length(ent) - 4)))
    else out = out utf8(substr(ent, 3, length(ent) - 3) + 0)
    s = substr(s, RSTART + RLENGTH)
  }
  return out s
}
BEGIN { RS = "<" }
/^w:t[ >]/ { i = index($0, ">"); if (substr($0, i - 1, 1) != "/") printf "%s", decode(substr($0, i + 1)); next }
/^\/w:p>/ { printf "\n"; next }
/^w:(tab|br)[ \/>]/ { printf " "; next }
'

# docx_text FILE -> the document text on stdout.
# Exit 2 = not a readable .docx (not a zip, or no word/document.xml),
#      3 = readable but contains no text.
docx_text() {
  local members text
  members=$(unzip -Z1 "$1" 2>/dev/null) || return 2
  printf '%s\n' "$members" | grep -qx 'word/document.xml' || return 2
  text=$(printf '%s\n' "$members" \
    | grep -E '^word/(document|header[0-9]+|footer[0-9]+|footnotes|endnotes)\.xml$' \
    | LC_ALL=C sort \
    | while IFS= read -r member; do
        unzip -p "$1" "$member" 2>/dev/null | LC_ALL=C awk "$LIB_DOCX_AWK"
        printf '\n'
      done)
  if [ -z "$(printf '%s' "$text" | tr -d ' \t\r\n')" ]; then
    return 3
  fi
  printf '%s\n' "$text"
}

# docx_dates FILE -> "created<TAB>modified" from docProps/core.xml, or nothing.
docx_dates() {
  unzip -p "$1" docProps/core.xml 2>/dev/null | LC_ALL=C awk '
    BEGIN { RS = "<" }
    /^dcterms:created[ >]/ { c = substr($0, index($0, ">") + 1) }
    /^dcterms:modified[ >]/ { m = substr($0, index($0, ">") + 1) }
    END { gsub(/[ \t\r\n]+/, "", c); gsub(/[ \t\r\n]+/, "", m); if (c != "" || m != "") printf "%s\t%s\n", c, m }
  '
}

# repo_root -> absolute path of the repo (the parent of scripts/).
repo_root() {
  (cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
}
