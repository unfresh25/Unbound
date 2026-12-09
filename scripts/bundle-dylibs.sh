#!/usr/bin/env bash
# Copies Homebrew dylibs that Wine loads (and everything they link to) into $ROOT/lib,
# rewrites their install names to @loader_path, and ad-hoc re-signs them.
# Usage: bundle-dylibs.sh <wine-root> <dylib>...
set -euo pipefail
ROOT="$1"; shift
DEST="$ROOT/lib"
mkdir -p "$DEST"

queue=("$@")
declare -A seen=()
while ((${#queue[@]})); do
  src="${queue[0]}"; queue=("${queue[@]:1}")
  real="$(python3 -c 'import os,sys;print(os.path.realpath(sys.argv[1]))' "$src")"
  name="$(basename "$src")"
  [[ -n "${seen[$name]:-}" ]] && continue
  seen[$name]=1
  cp -f "$real" "$DEST/$name"
  chmod u+w "$DEST/$name"
  install_name_tool -id "@rpath/$name" "$DEST/$name"
  while read -r dep; do
    case "$dep" in
      /usr/local/*|/opt/homebrew/*)
        depname="$(basename "$dep")"
        install_name_tool -change "$dep" "@loader_path/$depname" "$DEST/$name"
        queue+=("$dep")
        ;;
    esac
  done < <(otool -L "$DEST/$name" | tail -n +2 | awk '{print $1}')
done

for f in "$DEST"/*.dylib; do
  codesign --force --sign - "$f" >/dev/null 2>&1
done
echo "bundled ${#seen[@]} dylibs into $DEST"
