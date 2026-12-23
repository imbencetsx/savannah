#!/bin/bash
# savannah: Search with patches on top. This keeps the patches small, marked
# and easy to carry onto each new Search (see PATCHES.md).
#
#   ./savannah.sh footprint   what savannah changes in Search's own files,
#                             file by file, against the Search last merged
#                             (the working tree, committed or not)
#   ./savannah.sh untagged    every change in Search's files with no
#                             [savannah] mark on it or around it (a
#                             `[savannah] begin` … `end` block): each one is
#                             a patch nobody will recognise at the next merge
#   ./savannah.sh merge       fetch Search (the `upstream` remote), merge its
#                             main on a branch of its own, merge-search-<version>,
#                             and list what conflicts, with PATCHES.md's rule
#   ./savannah.sh test [flt]  build SearchTests (skipping DevTools) and run
#                             Savannah's unit tests (or <flt>) in parallel
#   ./savannah.sh test-all    run the full SearchTests suite in parallel
#   ./savannah.sh release-key make the release key once (kept in this Mac's
#                             Keychain) and put its public half in the app
#   ./savannah.sh test-intel  build the Intel app and the unit tests for Intel
#                             and run the tests under Rosetta (Apple silicon)
#   ./savannah.sh release ["notes"]
#                             build the DMGs, Apple silicon and Intel (one:
#                             SAVANNAH_RELEASE_ARCHS=arm64), sign
#                             savannah-update.json for them and publish all
#                             as the latest GitHub release: every savannah
#                             out there updates itself to it
#   ./savannah.sh copy [Name]  build a second savannah, "[savannah] Name"
#                             (Play unless named), and put it in
#                             /Applications beside the one you use: its own
#                             bundle id, settings, sign-ins, tabs and data
#                             folder, starting from your settings the first
#                             time (SAVANNAH_COPY_FRESH=1: from none), and it
#                             never updates itself (SavannahCopy.swift)
#
# Search's files are everything outside what savannah adds: the Savannah/
# and savannah/ folders, PATCHES.md, SAVANNAH.md, CHANGELOG-savannah.md,
# AGENTS.md, CLAUDE.md, this script, the icon, Fonts/ and site/.
set -euo pipefail
cd "$(dirname "$0")"

UPSTREAM_REMOTE="${SAVANNAH_UPSTREAM:-upstream}"
UPSTREAM_BRANCH="$UPSTREAM_REMOTE/main"

# Savannah's own files: never counted as changes to Search.
OURS=(
  ':!CLI' ':!Sources/Search/Savannah' ':!Tests/SearchTests/Savannah' ':!Tests/savannah'
  ':!PATCHES.md' ':!SAVANNAH.md' ':!CHANGELOG-savannah.md' ':!AGENTS.md' ':!CLAUDE.md'
  ':!Package.resolved' ':!scripts/savannah-cef.json' ':!scripts/savannah-chromium.sh'
  ':!savannah.sh' ':!scripts/savannah-sign.swift' ':!Icon/AppIcon.icon' ':!Icon/AppIcon.icns' ':!Fonts' ':!Showcases' ':!scripts/showcases' ':!docs' ':!site'
)

UPSTREAM_URL="https://github.com/driceroland/Search.git"

# The Search savannah's changes are counted against: the one being merged
# while a merge is under way (its conflicts still being settled, before
# its commit), else the last one merged.
base() {
  if git rev-parse --verify -q MERGE_HEAD >/dev/null; then
    git rev-parse MERGE_HEAD
    return
  fi
  git rev-parse --verify -q "$UPSTREAM_BRANCH" >/dev/null || {
    echo "no $UPSTREAM_BRANCH: git remote add $UPSTREAM_REMOTE $UPSTREAM_URL && git fetch $UPSTREAM_REMOTE" >&2
    exit 1
  }
  git merge-base HEAD "$UPSTREAM_BRANCH"
}

# A fresh clone has only savannah's remote: Search's must be added once.
has_upstream() {
  git remote get-url "$UPSTREAM_REMOTE" >/dev/null 2>&1 || {
    echo "no remote called $UPSTREAM_REMOTE. Add Search once, then merge again:" >&2
    echo "  git remote add $UPSTREAM_REMOTE $UPSTREAM_URL" >&2
    exit 1
  }
}

# Files new to Search's folders and not yet added to git: the working tree
# counts them too, as a diff from nothing.
untracked() {
  git ls-files --others --exclude-standard -z -- . "${OURS[@]}" \
    | while IFS= read -r -d '' path; do git diff --no-index "$@" /dev/null "$path" || true; done
}

# Search's files as the working tree has them against `base`: tracked
# changes and untracked files alike.
changes() {
  local from="$1"; shift
  git diff "$@" "$from" -- . "${OURS[@]}"
  untracked "$@"
}

footprint() {
  local from; from="$(base)"
  echo "savannah's changes to Search's files, against $(git log -1 --format='%h %s' "$from"):"
  changes "$from" --numstat \
    | awk '{ t += $1 + $2; n++; printf "%6s +%-5s -%-5s %s\n", $1 + $2, $1, $2, $3 }' \
    | sort -rn
  changes "$from" --numstat \
    | awk '{ t += $1 + $2; n++ } END { printf "%d lines in %d files\n", t, n }'
}

untagged() {
  local from; from="$(base)"
  # Each added line needs its own [savannah], or a `[savannah] begin` …
  # `[savannah] end` block of the file around it (blank lines go with their
  # hunk). What a hunk only deletes needs a mark in the hunk, or a block
  # around the place it was.
  changes "$from" -U0 | python3 -c '
import sys, re, subprocess
file = None; hunk = None; span = None; lines = []; bad = 0; blocks = {}; at = 0
def regions(path):
    if path not in blocks:
        try: text = open(path, encoding="utf-8", errors="replace").read()
        except OSError: text = ""
        found, start = [], None
        for n, l in enumerate(text.splitlines(), 1):
            if "[savannah] begin" in l: start = n
            elif "[savannah] end" in l and start is not None: found.append((start, n)); start = None
        blocks[path] = found
    return blocks[path]
def inside(n):
    return any(s <= n <= e for s, e in regions(file))
def done():
    global bad
    if hunk is None: return
    marked = any("[savannah]" in l for _, l in lines)
    added = [(n, l) for n, l in lines if l.startswith("+")]
    if added:
        loose = [(n, l) for n, l in added
                 if "[savannah]" not in l and not inside(n) and (l[1:].strip() or not marked)]
    else:
        loose = [] if marked or inside(span[0]) or inside(span[0] + 1) else lines
    if not loose: return
    bad += 1
    print(f"{file}:{loose[0][0] or hunk}")
    for _, l in loose[:6]: print("    " + l[:120])
    if len(loose) > 6: print(f"    … {len(loose) - 6} more")
for raw in sys.stdin:
    line = raw.rstrip("\n")
    if line.startswith("diff --git"):
        done(); hunk = None; lines = []
    elif hunk is None and line.startswith("+++ "):
        # A header only before the first hunk: inside one, "+++" is an added line.
        file = line[6:] if line.startswith("+++ b/") else line[4:]
    elif line.startswith("@@"):
        done(); lines = []
        m = re.match(r"@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))?", line)
        start = int(m.group(1)); count = int(m.group(2) or 1)
        hunk = str(start); span = (start, start + max(count, 1) - 1); at = start
    elif hunk is not None and line.startswith("+"):
        lines.append((at, line)); at += 1
    elif hunk is not None and line.startswith("-"):
        lines.append((0, line))
done()
print(f"{bad} change(s) without a [savannah] mark" if bad else "every change to Search is marked [savannah]")
sys.exit(1 if bad else 0)
'
}

merge() {
  [ -z "$(git status --porcelain)" ] || { echo "commit or stash first: the working tree isn't clean" >&2; exit 1; }
  has_upstream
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
    echo "Then: swift build, swift test, ./savannah.sh untagged (it counts against"
    echo "the Search being merged until the merge is committed), and commit."
  fi
}

test_savannah() {
  local filter="${1:-}"
  if [ -z "$filter" ]; then
    filter="$(grep -hE '^(final class|struct) [A-Za-z0-9_]+Tests' Tests/SearchTests/Savannah/*.swift \
      | sed -E 's/^(final class|struct) ([A-Za-z0-9_]+).*/\2/' \
      | paste -sd '|' -)"
  fi
  swift build --target SearchTests
  swift test --skip-build --parallel --filter "$filter"
}

test_all() {
  if [ "$#" -gt 0 ]; then
    swift test --parallel --filter "$1"
  else
    swift test --parallel
  fi
}

KEY_SERVICE="savannah-release"
KEY_ACCOUNT="ed25519"
KEY_SOURCE="Sources/Search/Savannah/SavannahUpdates.swift"
RELEASE_REPO="imbencetsx/savannah"

compiled_key() { sed -n 's/.*static let publicKey = "\([^"]*\)".*/\1/p' "$KEY_SOURCE"; }
stored_key() { security find-generic-password -s "$KEY_SERVICE" -a "$KEY_ACCOUNT" -w 2>/dev/null || true; }

release_key() {
  local key public
  key="$(stored_key)"
  if [ -z "$key" ]; then
    key="$(swift scripts/savannah-sign.swift keygen)"
    security add-generic-password -s "$KEY_SERVICE" -a "$KEY_ACCOUNT" -l "savannah release key" -w "$key" -U
    echo "made a new release key, kept in the login Keychain as \"savannah release key\"."
    echo "Back it up (a password manager): without it no release can be made that"
    echo "the apps already out there accept. To see it:"
    echo "  security find-generic-password -s $KEY_SERVICE -a $KEY_ACCOUNT -w"
  fi
  public="$(printf '%s' "$key" | swift scripts/savannah-sign.swift public)"
  if [ "$(compiled_key)" != "$public" ]; then
    sed -i '' "s|static let publicKey = \"[^\"]*\"|static let publicKey = \"$public\"|" "$KEY_SOURCE"
    echo "public key put in $KEY_SOURCE: commit it, and every build from now on trusts it"
  fi
  echo "public key: $public"
}

# Every program in an app not built for this chip: its own, Chromium's
# framework and helpers. Empty when the app is whole.
other_chips() {
  local app="$1" arch="$2" file
  while IFS= read -r -d '' file; do
    lipo -archs "$file" >/dev/null 2>&1 || continue
    [ "$(lipo -archs "$file")" = "$arch" ] || echo "$file: $(lipo -archs "$file")"
  done < <(find "$app" -type f \( -perm +111 -o -name '*.dylib' \) -print0)
}

# Intel, on a Mac with Apple silicon: the app (whole, for Intel) and
# savannah's unit tests, built for Intel and run under Rosetta.
test_intel() {
  arch -x86_64 /usr/bin/true 2>/dev/null || { echo "test-intel needs Rosetta: softwareupdate --install-rosetta" >&2; exit 1; }
  SEARCH_ARCH=x86_64 ./build.sh
  local wrong; wrong="$(other_chips build/intel/Search.app x86_64)"
  [ -z "$wrong" ] || { echo "not built for Intel:" >&2; echo "$wrong" >&2; exit 1; }
  local filter
  filter="$(grep -hE '^(final class|struct) [A-Za-z0-9_]+Tests' Tests/SearchTests/Savannah/*.swift \
    | sed -E 's/^(final class|struct) ([A-Za-z0-9_]+).*/SearchTests.\2/' | paste -sd ',' -)"
  swift build --arch x86_64 --target SearchTests
  arch -x86_64 xcrun xctest -XCTest "$filter" .build/out/Products/Debug/SearchTests.xctest
}

release() {
  local notes="${1:-}" key public version build tag remote head arch out dmg mount inside ok json sig
  local archs="${SAVANNAH_RELEASE_ARCHS:-arm64 x86_64}" dmgs=() files=()
  command -v gh >/dev/null || { echo "release needs the GitHub CLI (gh), signed in" >&2; exit 1; }
  git diff --quiet && git diff --cached --quiet || { echo "commit first: a release is made from what is committed" >&2; exit 1; }
  head="$(git rev-parse HEAD)"
  # GitHub's savannah itself has this commit, asked now, not a remote
  # branch remembered from the last fetch.
  remote="$(git remote -v | awk -v r="$RELEASE_REPO" '$3 == "(push)" && ($2 ~ "[:/]" r "(\\.git)?$") {print $1; exit}')"
  [ -n "$remote" ] || { echo "no git remote is github.com/$RELEASE_REPO" >&2; exit 1; }
  git fetch --quiet "$remote"
  [ -n "$(git branch -r --contains "$head" --list "$remote/*")" ] || { echo "push first: $remote doesn't have $head" >&2; exit 1; }
  key="$(stored_key)"
  [ -n "$key" ] || { echo "no release key in this Mac's Keychain: ./savannah.sh release-key" >&2; exit 1; }
  public="$(printf '%s' "$key" | swift scripts/savannah-sign.swift public)"
  [ "$(compiled_key)" = "$public" ] || { echo "the app's public key isn't this Keychain's: ./savannah.sh release-key, commit, push" >&2; exit 1; }

  # Every chip's build under one build number: one release, one manifest
  # naming a disk image for each, as the updater reads only the latest.
  build="$(date +%Y%m%d%H%M)"
  version="$(tr -d '[:space:]' < VERSION)"
  tag="v$version-$build"
  ! git ls-remote --exit-code --tags "$remote" "refs/tags/$tag" >/dev/null 2>&1 || { echo "$tag is already on $remote" >&2; exit 1; }
  for arch in $archs; do
    case "$arch" in
      arm64) out=build ;;
      x86_64) out=build/intel ;;
      *) echo "SAVANNAH_RELEASE_ARCHS: arm64 and/or x86_64, not $arch" >&2; exit 1 ;;
    esac
    SEARCH_ARCH="$arch" SAVANNAH_BUILD="$build" ./build.sh release dmg
    dmg="$out/Savannah-$version-$arch.dmg"
    [ -f "$dmg" ] || { echo "no $dmg" >&2; exit 1; }
    # The disk image holds this very build, for this chip, whole, made for
    # a release, before anything goes up.
    mount="$(mktemp -d)"
    hdiutil attach "$dmg" -nobrowse -readonly -noautoopen -mountpoint "$mount" >/dev/null
    inside="$(find "$mount" -maxdepth 1 -name '*.app' -type d | head -1)"
    ok=1
    { [ -n "$inside" ] \
      && [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$inside/Contents/Info.plist")" = "$build" ] \
      && [ "$(/usr/libexec/PlistBuddy -c 'Print SavannahReleaseBuild' "$inside/Contents/Info.plist")" = true ] \
      && [ -z "$(other_chips "$inside" "$arch")" ] \
      && codesign --verify --deep --strict "$inside"; } || ok=0
    hdiutil detach "$mount" -force >/dev/null; rmdir "$mount" 2>/dev/null || true
    [ "$ok" = 1 ] || { echo "$dmg doesn't hold build $build for $arch, whole" >&2; exit 1; }
    dmgs+=("$dmg")
    files+=("$arch" "$(basename "$dmg")" "$(shasum -a 256 "$dmg" | cut -d' ' -f1)" "$(stat -f%z "$dmg")")
  done

  json="build/savannah-update.json"
  sig="$json.sig"
  python3 - "$json" "$RELEASE_REPO" "$version" "$build" "$notes" \
    "$(/usr/libexec/PlistBuddy -c 'Print LSMinimumSystemVersion' build/Search.app/Contents/Info.plist)" "${files[@]}" <<'PY'
import json, sys
out, repo, version, build, notes, minimum, *rest = sys.argv[1:]
files = {rest[i]: {"name": rest[i + 1], "sha256": rest[i + 2], "size": int(rest[i + 3])}
         for i in range(0, len(rest), 4)}
manifest = {"app": "savannah", "repo": repo, "version": version, "build": int(build),
            "minimumSystemVersion": minimum, "notes": notes, "files": files}
open(out, "w").write(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
PY
  printf '%s' "$key" | swift scripts/savannah-sign.swift sign "$json" "$sig"
  swift scripts/savannah-sign.swift verify "$json" "$sig" "$public" >/dev/null

  # The tag first, on GitHub, at the commit built; the release only on it.
  git tag "$tag" "$head"
  git push --quiet "$remote" "refs/tags/$tag"
  [ "$(git ls-remote "$remote" "refs/tags/$tag" | cut -f1)" = "$head" ] || { echo "$tag on $remote isn't $head" >&2; exit 1; }
  gh release create "$tag" --repo "$RELEASE_REPO" --verify-tag --latest \
    --title "savannah $version ($build)" \
    --notes "${notes:+$notes

}Savannah-…-arm64.dmg is for Macs with Apple silicon, Savannah-…-x86_64.dmg for Intel Macs. Open the disk image and drag savannah to Applications. savannah updates itself from here on.
The first time only, macOS asks: Control-click savannah in Applications and choose Open." \
    "${dmgs[@]}" "$json" "$sig"
  # Read back as the apps will.
  gh api "repos/$RELEASE_REPO/releases/latest" --jq '.tag_name + " " + ([.assets[].name] | join(", "))'
}

copy() {
  local name="${1:-Play}"
  [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9\ -]*$ ]] || { echo "copy: a name of letters, digits, spaces and dashes" >&2; exit 1; }
  local id="com.officecommun.search.copy.$(printf '%s' "$name" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9')"
  local shown="[savannah] $name"
  local out="build/copy/$shown.app" dest="/Applications/$shown.app"
  ./build.sh
  rm -rf "$out"; mkdir -p build/copy
  ditto build/Search.app "$out"
  local plist="$out/Contents/Info.plist" buddy=/usr/libexec/PlistBuddy
  "$buddy" -c "Set :CFBundleIdentifier $id" -c "Set :CFBundleName $shown" -c "Set :CFBundleDisplayName $shown" \
    -c "Set :SavannahUpdates false" "$plist"
  "$buddy" -c "Delete :SavannahCopy" "$plist" 2>/dev/null || true
  "$buddy" -c "Add :SavannahCopy string $name" "$plist"
  local strings="$out/Contents/Resources/en.lproj/InfoPlist.strings"
  [ -f "$strings" ] && printf '"CFBundleDisplayName" = "%s";\n"CFBundleName" = "%s";\n' "$shown" "$shown" > "$strings"
  codesign --force --sign - --identifier "$id" "$out"
  codesign --verify --deep --strict "$out"
  # Its settings start as yours, the first time only; your tabs, sign-ins
  # and data stay yours alone.
  if ! defaults read "$id" >/dev/null 2>&1 && [ "${SAVANNAH_COPY_FRESH:-}" != 1 ]; then
    defaults export com.officecommun.search - | defaults import "$id" -
  fi
  # Swapped in whole, as an update is: a copy left open keeps running.
  local stage
  stage="$(mktemp -d /Applications/.savannah-copy.XXXX)"; rmdir "$stage"
  ditto "$out" "$stage"
  if [ -e "$dest" ]; then
    python3 -c 'import ctypes,sys; sys.exit(ctypes.CDLL(None).renamex_np(sys.argv[1].encode(), sys.argv[2].encode(), 2))' "$stage" "$dest"
    mv "$stage" "build/copy/old-$(date +%s).app"   # the one before, maybe still open
  else
    mv "$stage" "$dest"
  fi
  echo "$shown is in /Applications ($id); its data: ~/Library/Application Support/Search (savannah $name)"
}

case "${1:-}" in
  footprint) footprint ;;
  untagged) untagged ;;
  merge) merge ;;
  test) shift; test_savannah "${1:-}" ;;
  test-all) shift; test_all "$@" ;;
  test-intel) test_intel ;;
  release-key) release_key ;;
  release) shift; release "${1:-}" ;;
  copy) shift; copy "${1:-}" ;;
  *) sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
