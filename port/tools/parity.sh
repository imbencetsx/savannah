#!/usr/bin/env bash
# The port's inventory, kept by a script so no Swift file is ever missed.
#
#   port/tools/parity.sh --write   add a row to PARITY.md for every Swift
#                                  file, unit test and probe that has none,
#                                  refresh what each says it does, drop
#                                  rows for files that are gone, and count
#   port/tools/parity.sh --check   fail when a file has no row (or a row
#                                  has no file), a status isn't one of the
#                                  words, an `impossible` has no evidence,
#                                  or the totals are stale. CI runs this.
#   port/tools/parity.sh --list    the files that need a row, one a line
#
# The Swift app isn't on this branch: port-rust holds the Rust port alone.
# Its files are read from a git ref of the same repository, savannah's main
# by default, without checking it out; SAVANNAH_SWIFT_REF names another
# ref and SAVANNAH_SWIFT_DIR a checkout on disk. -v says which rows'
# descriptions changed.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
port="$(dirname "$here")"
md="$port/PARITY.md"
mode=check verbose=0
for arg in "$@"; do
  case "$arg" in
    --write) mode=write ;;
    --check) mode=check ;;
    --list) mode=list ;;
    -v) verbose=1 ;;
    *) sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 2 ;;
  esac
done

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [ -n "${SAVANNAH_SWIFT_DIR:-}" ]; then
  src="$SAVANNAH_SWIFT_DIR"
  source_label="$src"
else
  ref="${SAVANNAH_SWIFT_REF:-}"
  if [ -z "$ref" ]; then
    for r in savannah/main origin/main main; do
      if git -C "$port" rev-parse -q --verify "$r^{commit}" >/dev/null; then ref="$r"; break; fi
    done
  fi
  [ -n "$ref" ] || { echo "parity: no Swift source; set SAVANNAH_SWIFT_REF or SAVANNAH_SWIFT_DIR" >&2; exit 2; }
  mkdir -p "$work/src"
  # Paths are the repository's own, from its top, whatever the cwd.
  git -C "$(git -C "$port" rev-parse --show-toplevel)" archive "$ref" Sources Engine Tests | tar -x -C "$work/src"
  src="$work/src"
  source_label="\`$ref\` at $(git -C "$port" rev-parse --short "$ref^{commit}")"
fi
[ -d "$src/Sources/Search" ] || { echo "parity: $src has no Sources/Search" >&2; exit 2; }

export LC_ALL=C
inv="$work/inventory.tsv"
: > "$inv"

# Every Swift file of Search, savannah and the plugin contract; each
# developer tools package and the on-device engine as one row apiece.
( cd "$src/Sources" && find Search SearchPluginAPI -name '*.swift' | sort ) > "$work/swift"
( cd "$src/Sources" && xargs awk -f "$here/describe.awk" < "$work/swift" ) | sed 's/^/swift	/' >> "$inv"
for d in "$src"/Sources/DevTools*/; do
  name="$(basename "$d")"
  files="$(find "$d" -name '*.swift' | wc -l | tr -d ' ')"
  printf 'swift\t%s/\tA developer tools package (Settings › About › Developer): %s Swift files of AppKit and WebKit, built against SearchPluginAPI and loaded only when one of its tools is first used.\n' "$name" "$files" >> "$inv"
done
if [ -d "$src/Engine" ]; then
  lines="$(wc -l < "$src/Engine/search-ai-engine.cpp" | tr -d ' ')"
  printf 'swift\tEngine/\tThe on-device AI engine: search-ai-engine.cpp (%s lines), one JSON object a line on stdin and stdout, sandboxed with no network and no files (its entitlements), with its Info.plist.\n' "$lines" >> "$inv"
fi

# The Swift unit tests, which become Rust tests in the crate that took the
# logic over, and the probes, which drive the built app over the bench.
( cd "$src/Tests" && find SearchTests -name '*.swift' | sort ) > "$work/tests"
( cd "$src/Tests" && xargs awk -f "$here/describe.awk" < "$work/tests" ) | sed 's/^/tests	/' >> "$inv"
( cd "$src" && ls Tests/*.py Tests/savannah/*.py | sort ) > "$work/probes"
( cd "$src" && xargs awk -f "$here/describe.awk" < "$work/probes" ) | sed 's/^/probes	/' >> "$inv"

# Sorted by key within each section, so the tables read alphabetically.
sort -t '	' -k1,1 -k2,2 -s "$inv" -o "$inv"

if [ "$mode" = list ]; then
  cut -f2 "$inv"
  exit 0
fi

# Which probes name which Swift file, for a new row's first guess at its proof.
( cd "$src" && grep -o '[A-Z][A-Za-z0-9]*\.swift' Tests/*.py Tests/savannah/*.py || true ) \
  | awk -F: '{ print $2 "\t" $1 }' > "$work/mentions"

if [ ! -f "$md" ]; then
  printf '# Parity\n\n<!-- parity:totals -->\n<!-- /parity:totals -->\n\n## Swift files\n\n<!-- parity:swift -->\n<!-- /parity:swift -->\n\n## Unit tests\n\n<!-- parity:tests -->\n<!-- /parity:tests -->\n\n## Probes\n\n<!-- parity:probes -->\n<!-- /parity:probes -->\n' > "$md"
fi

if [ "$mode" = write ]; then
  awk -v mode=write -v verbose="$verbose" -v source="$source_label" \
      -v planfile="$here/parity-plan.txt" -v mentionfile="$work/mentions" \
      -v invfile="$inv" -v mdfile="$md" \
      -f "$here/parity.awk" "$here/parity-plan.txt" "$work/mentions" "$inv" "$md" > "$work/PARITY.md"
  mv "$work/PARITY.md" "$md"
  sed -n '/^<!-- parity:totals -->$/,/^<!-- \/parity:totals -->$/p' "$md" | sed '1d;$d'
else
  awk -v mode=check -v verbose="$verbose" -v source="$source_label" \
      -v planfile="$here/parity-plan.txt" -v mentionfile="$work/mentions" \
      -v invfile="$inv" -v mdfile="$md" \
      -f "$here/parity.awk" "$here/parity-plan.txt" "$work/mentions" "$inv" "$md"
  echo "parity: every Swift file, unit test and probe has its row"
fi
