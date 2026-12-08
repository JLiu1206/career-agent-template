#!/usr/bin/env bash
# Extract text and dates from the documents in inbox/ for /start.
#
#   bash scripts/extract-docs.sh inbox [--out .setup]
#
# Writes <out>/<name>.txt for every document this script can read, and
# <out>/manifest.tsv with one tab-separated line per file:
#   file text_file sha256 size_bytes created modified date_source words status
#
# status:       ok | needs-read-tool (every PDF: Claude reads it with the
#               Read tool. Also a .docx that is not a readable Word file,
#               which needs exporting again) | unsupported
#               | unreadable (the file cannot be opened right now: it is open
#               in another app, still downloading from the cloud, or locked)
# date_source:  docx-core (dates stored inside the Word file) | pdf-info
#               (dates stored inside the PDF) | file-mtime (when the file was
#               last saved on this computer: a guess, not when it was written)
#
# Exit 0 when the inbox has at least one document, 2 when it is missing or empty.

. "$(dirname "$0")/lib.sh"

inbox=""
out=".setup"
while [ $# -gt 0 ]; do
  case "$1" in
    --out)
      [ $# -ge 2 ] || { echo "usage: extract-docs.sh INBOX [--out DIR]" >&2; exit 2; }
      out="$2"; shift 2 ;;
    *) if [ -z "$inbox" ]; then inbox="$1"; shift; else echo "usage: extract-docs.sh INBOX [--out DIR]" >&2; exit 2; fi ;;
  esac
done
[ -n "$inbox" ] || { echo "usage: extract-docs.sh INBOX [--out DIR]" >&2; exit 2; }

mtime_iso() {
  local epoch
  if epoch=$(stat -f %m "$1" 2>/dev/null); then
    date -u -r "$epoch" +%Y-%m-%dT%H:%M:%SZ
  else
    epoch=$(stat -c %Y "$1")
    date -u -d "@$epoch" +%Y-%m-%dT%H:%M:%SZ
  fi
}

# pdf_date FILE KEY -> ISO 8601 from a "/KEY (D:YYYYMMDDHHmmSS" entry, or nothing.
pdf_date() {
  LC_ALL=C grep -a -o "/$2 *(D:[0-9]*" "$1" 2>/dev/null | head -n 1 | LC_ALL=C awk '{
    d = $0; sub(/.*D:/, "", d)
    if (length(d) < 4) exit
    d = substr(d, 1, 14); d = d substr("00000101000000", length(d) + 1)
    printf "%s-%s-%sT%s:%s:%sZ\n", substr(d, 1, 4), substr(d, 5, 2), substr(d, 7, 2), substr(d, 9, 2), substr(d, 11, 2), substr(d, 13, 2)
  }'
}

files=()
shopt -s nullglob dotglob
for path in "$inbox"/*; do
  [ -f "$path" ] || continue
  name=$(basename "$path")
  lower=$(printf '%s' "$name" | tr 'A-Z' 'a-z')
  case "$lower" in
    readme.md | .ds_store | .localized | thumbs.db | desktop.ini) continue ;;
    .* | '~$'*) continue ;;
  esac
  files+=("$path")
done
shopt -u dotglob

if [ ${#files[@]} -eq 0 ]; then
  echo "ERROR: no documents found in inbox folder $inbox. Put your CV and past applications there." >&2
  exit 2
fi

mkdir -p "$out"
manifest="$out/manifest.tsv"
printf 'file\ttext_file\tsha256\tsize_bytes\tcreated\tmodified\tdate_source\twords\tstatus\n' > "$manifest"
used_names=""

for path in "${files[@]}"; do
  name=$(basename "$path")
  stem="${name%.*}"
  ext=""
  case "$name" in *.*) ext=$(printf '%s' "${name##*.}" | tr 'A-Z' 'a-z') ;; esac
  created=""; modified=""; source="file-mtime"; status="ok"; text=""; has_text=0; hint=""
  sha=""; size=0
  if [ -r "$path" ]; then
    sha=$(sha256_of "$path" 2>/dev/null)
    size=$(file_size "$path" 2>/dev/null)
    [ -n "$size" ] || size=0
  fi

  if [ -z "$sha" ]; then
    # Open in another app, still downloading from the cloud, or no permission.
    status="unreadable"; size=0
    hint=" (close it in other apps, or wait for it to finish downloading, then run this again)"
  else
    case "$ext" in
      docx)
        if text=$(docx_text "$path"); then has_text=1; else status="needs-read-tool"; fi
        dates=$(docx_dates "$path")
        if [ -n "$dates" ]; then
          created=$(printf '%s' "$dates" | cut -f1); modified=$(printf '%s' "$dates" | cut -f2)
          source="docx-core"
        fi
        ;;
      pdf)
        status="needs-read-tool"
        created=$(pdf_date "$path" CreationDate); modified=$(pdf_date "$path" ModDate)
        if [ -n "$created" ] || [ -n "$modified" ]; then source="pdf-info"; fi
        ;;
      md | markdown | txt)
        text=$(cat "$path"); has_text=1
        ;;
      *)
        status="unsupported"
        case "$ext" in pages | gdoc | odt | doc | rtf) hint=" (export it as .docx or .pdf)" ;; esac
        ;;
    esac
  fi
  if [ "$source" = "file-mtime" ]; then
    created=$(mtime_iso "$path"); modified="$created"
  fi

  text_file=""
  words=0
  if [ $has_text -eq 1 ]; then
    text_file="$stem.txt"
    # Compare without case: Mac and Windows disks treat CV.txt and cv.txt as one file.
    if printf '%s\n' "$used_names" | grep -Fqxi -- "$text_file"; then text_file="$stem-$ext.txt"; fi
    used_names="$used_names
$text_file"
    printf '%s\n' "$text" > "$out/$text_file"
    words=$(printf '%s\n' "$text" | wc -w | tr -d ' \t')
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$text_file" "$sha" "$size" "$created" "$modified" \
    "$source" "$words" "$status" >> "$manifest"
  printf '%-16s %-10s %6s words  %s%s\n' "$status" "$source" "$words" "$name" "$hint"
done

echo "Wrote $manifest"
exit 0
