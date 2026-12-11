#!/usr/bin/env bash
# The Mac's probes, run against the port.
#
#   tools/probe.sh prepare               Tests/ from the Swift branch, with
#                                        port/probes/ laid over it, into .probes/
#   tools/probe.sh run --app BIN P...    runs probes P (names in Tests/) there
#
# prepare needs git (the Swift side is read from SAVANNAH_SWIFT_REF, as
# parity.sh reads it); run needs python3 and nothing else, so it can run
# where the app runs: in tools/linux.sh --gui, on Windows, on CI.
set -euo pipefail
port=$(cd "$(dirname "$0")/.." && pwd)
dir="$port/.probes"

case "${1:-}" in
prepare)
  top=$(git -C "$port" rev-parse --show-toplevel)
  ref=${SAVANNAH_SWIFT_REF:-}
  if [ -z "$ref" ]; then
    for r in savannah/main origin/main main; do
      if git -C "$top" rev-parse -q --verify "$r^{commit}" >/dev/null; then ref=$r; break; fi
    done
  fi
  rm -rf "$dir" && mkdir -p "$dir"
  git -C "$top" archive "$ref" Tests | tar -x -C "$dir"
  # The port's own probes, and the ones edited for a platform, replace the
  # Mac's; its harness takes the head of split_view.py and keeps the rest.
  mac="$dir/Tests/split_view.py"
  tail=$(grep -n '^def frames(' "$mac" | head -1 | cut -d: -f1)
  for p in "$port"/probes/*.py; do cp "$p" "$dir/Tests/"; done
  git -C "$top" show "$ref:Tests/split_view.py" | tail -n "+$tail" >> "$mac"
  echo "prepared $dir/Tests from $ref ($(git -C "$top" rev-parse --short "$ref"))"
  ;;
run)
  shift
  [ "${1:-}" = --app ] && { export SAVANNAH_APP=$2; shift 2; }
  [ -n "${SAVANNAH_APP:-}" ] || { echo "run needs --app BIN or SAVANNAH_APP" >&2; exit 2; }
  [ -d "$dir/Tests" ] || { echo "run tools/probe.sh prepare first" >&2; exit 2; }
  export SAVANNAH_PORT="$port"
  # The probes print ⌘ and ⇧; Windows' console would refuse them.
  export PYTHONUTF8=1 PYTHONIOENCODING=utf-8
  # Windows' python3 can be the Store's stand-in, which runs nothing.
  if [ "${OS:-}" = Windows_NT ]; then py=${PYTHON:-python}; else py=${PYTHON:-python3}; fi
  passed=() failed=()
  for p in "$@"; do
    echo "== $p"
    if "$py" "$dir/Tests/$p"; then passed+=("$p"); else failed+=("$p"); fi
  done
  echo "probes: ${#passed[@]} passed, ${#failed[@]} failed${failed[*]+: ${failed[*]}}"
  [ ${#failed[@]} -eq 0 ]
  ;;
*)
  sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
  ;;
esac
