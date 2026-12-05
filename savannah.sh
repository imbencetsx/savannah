#!/bin/bash
# savannah: Search with patches on top. This keeps the patches small, marked
# and easy to carry onto each new Search (see PATCHES.md).
#
#   ./savannah.sh footprint   what savannah changes in Search's own files,
#                             file by file, against the Search last merged
#   ./savannah.sh untagged    every change in Search's files with no
#                             [savannah] mark in it: each one is a patch
#                             nobody will recognise at the next merge
#   ./savannah.sh merge       fetch Search (the `upstream` remote), merge its
#                             main on a branch of its own, merge-search-<version>,
#                             and list what conflicts, with PATCHES.md's rule
#
# Search's files are everything outside what savannah adds: Savannah/ and savannah/
# folders, PATCHES.md, CHANGELOG-savannah.md, AGENTS.md, CLAUDE.md, this
# script, and the icon.
set -euo pipefail
cd "$(dirname "$0")"

UPSTREAM_REMOTE="${SAVANNAH_UPSTREAM:-upstream}"
UPSTREAM_BRANCH="$UPSTREAM_REMOTE/main"

# Savannah's own files: never counted as changes to Search.
OURS=(
  ':!Sources/Search/Savannah' ':!Tests/SearchTests/Savannah' ':!Tests/savannah'
  ':!PATCHES.md' ':!CHANGELOG-savannah.md' ':!AGENTS.md' ':!CLAUDE.md'
  ':!savannah.sh' ':!Icon/AppIcon.icon' ':!Icon/AppIcon.icns'
)

base() {
  git rev-parse --verify -q "$UPSTREAM_BRANCH" >/dev/null || {
    echo "no $UPSTREAM_BRANCH: git remote add $UPSTREAM_REMOTE https://github.com/driceroland/Search.git && git fetch $UPSTREAM_REMOTE" >&2
    exit 1
  }
  git merge-base HEAD "$UPSTREAM_BRANCH"
}

footprint() {
  local from; from="$(base)"
  echo "savannah's changes to Search's files, against $(git log -1 --format='%h %s' "$from"):"
  git diff --numstat "$from" HEAD -- . "${OURS[@]}" \
    | awk '{ t += $1 + $2; n++; printf "%6s +%-5s -%-5s %s\n", $1 + $2, $1, $2, $3 }' \
    | sort -rn
  git diff --numstat "$from" HEAD -- . "${OURS[@]}" \
    | awk '{ t += $1 + $2; n++ } END { printf "%d lines in %d files\n", t, n }'
}

untagged() {
  local from; from="$(base)"
  git diff -U0 "$from" HEAD -- . "${OURS[@]}" | python3 -c '
import sys, re
file = None; hunk = None; lines = []; bad = 0
def done():
    global bad
    if hunk is None: return
    if not any("[savannah]" in l for l in lines):
        bad += 1
        print(f"{file}:{hunk}")
        for l in lines[:6]: print("    " + l[:120])
        if len(lines) > 6: print(f"    … {len(lines) - 6} more")
for raw in sys.stdin:
    line = raw.rstrip("\n")
    if line.startswith("diff --git"):
        done(); hunk = None; lines = []
    elif line.startswith("+++ "):
        file = line[6:] if line.startswith("+++ b/") else line[4:]
    elif line.startswith("@@"):
        done(); lines = []
        m = re.match(r"@@ -\d+(?:,\d+)? \+(\d+)", line)
        hunk = m.group(1) if m else "?"
    elif line.startswith(("+", "-")) and not line.startswith(("+++", "---")):
        lines.append(line)
done()
print(f"{bad} change(s) without a [savannah] mark" if bad else "every change to Search is marked [savannah]")
sys.exit(1 if bad else 0)
'
}

merge() {
  [ -z "$(git status --porcelain)" ] || { echo "commit or stash first: the working tree isn't clean" >&2; exit 1; }
  git fetch "$UPSTREAM_REMOTE"
  local version; version="$(git show "$UPSTREAM_BRANCH:VERSION" | tr -d '[:space:]')"
  local branch="merge-search-$version"
  git switch -c "$branch"
  if git merge --no-ff --no-edit "$UPSTREAM_BRANCH" -m "Merge Search $version (upstream main) into savannah"; then
    echo "merged Search $version on $branch with no conflicts"
  else
    echo
    echo "conflicts, on $branch:"
    git diff --name-only --diff-filter=U | sed 's/^/  /'
    echo
    echo "PATCHES.md says which patch each one is and how to keep it. The rule:"
    echo "Search's code wins only where it does the same thing as ours, and better."
    echo "Then: swift build, swift test, ./savannah.sh untagged, and commit."
  fi
}

case "${1:-}" in
  footprint) footprint ;;
  untagged) untagged ;;
  merge) merge ;;
  *) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
