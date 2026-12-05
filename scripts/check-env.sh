#!/usr/bin/env bash
# Check that Claude is running in this repo's folder and that the tools the
# scripts need are present. Run from the folder Claude is working in:
#
#   bash scripts/check-env.sh
#
# Prints, in order:  OS, ROOT, TOOLS, CLAUDE_CLI, then ENV: OK (exit 0)
# or ENV: PROBLEM <what> (exit 1).

case "$(uname -s 2>/dev/null)" in
  Darwin) os=mac ;;
  Linux) os=linux ;;
  MINGW* | MSYS* | CYGWIN*) os=windows ;;
  *) os=linux ;;
esac
echo "OS: $os"

here=$(pwd)
if [ -f "$here/CLAUDE.md" ] && [ -f "$here/scripts/check-env.sh" ]; then
  root=ok
  echo "ROOT: ok"
else
  root=bad
  echo "ROOT: wrong-folder $here"
fi

missing=""
for tool in unzip awk sed; do
  command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
done
if ! command -v shasum >/dev/null 2>&1 && ! command -v sha256sum >/dev/null 2>&1; then
  missing="$missing shasum"
fi
if [ -z "$missing" ]; then
  echo "TOOLS: ok"
else
  echo "TOOLS: missing${missing}"
fi

if command -v claude >/dev/null 2>&1; then
  echo "CLAUDE_CLI: present"
else
  echo "CLAUDE_CLI: absent"
fi

if [ "$root" != ok ]; then
  echo "ENV: PROBLEM wrong-folder"
  exit 1
fi
if [ -n "$missing" ]; then
  echo "ENV: PROBLEM missing-tools${missing}"
  exit 1
fi
echo "ENV: OK"
exit 0
