#!/bin/bash
# CefSwift builds and signs the architecture-specific sandbox helpers and
# verifies the pinned CEF archive. Keep these separate from SwiftPM's build.
set -euo pipefail
app="$PWD/$1"
arch="$2"
signer="${3:--}"
bin="$(dirname "$4")"
package="$PWD/.build/checkouts/CefSwift"
export PROJECT_DIR="$PWD" CODESIGNING_FOLDER_PATH="$app" ARCHS="$arch"
export CEF_CACHE_DIR="$PWD/.build/savannah-cef" CEF_MANIFEST="$PWD/scripts/savannah-cef.json"
# A platform whose archive names a "url" comes from there, not CEF's CDN:
# savannah-cef's builds with H.264 and AAC (github.com/imbencetsx/savannah-cef).
# CefSwift takes an archive already in its downloads when the SHA-1 matches,
# and keeps prepared builds by version: these get a cache of their own.
platform="$([ "$arch" = x86_64 ] && echo macosx64 || echo macosarm64)"
read -r name sha1 url < <(python3 -c 'import json,sys; a=json.load(open(sys.argv[1]))["platforms"][sys.argv[2]]["minimal"]; print(a["name"], a["sha1"], a.get("url", "-"))' "$CEF_MANIFEST" "$platform")
if [ "$url" != "-" ]; then
    export CEF_CACHE_DIR="$PWD/.build/savannah-cef-codecs"
    archive="$CEF_CACHE_DIR/downloads/$name"
    mkdir -p "$CEF_CACHE_DIR/downloads"
    if [ "$(shasum -a 1 "$archive" 2>/dev/null | cut -d' ' -f1)" != "$sha1" ]; then
        echo "[savannah] Downloading $url"
        curl --fail --location --retry 3 --progress-bar --output "$archive" "$url"
        got="$(shasum -a 1 "$archive" | cut -d' ' -f1)"
        [ "$got" = "$sha1" ] || { rm -f "$archive"; echo "SHA-1 of $name is $got, not $sha1" >&2; exit 1; }
    fi
fi
export CEFSWIFT_SCRATCH_DIR="$PWD/.build/cef-tools"
export TARGET_TEMP_DIR="$CEFSWIFT_SCRATCH_DIR/$arch-temp"
export EXPANDED_CODE_SIGN_IDENTITY="$signer"
mkdir -p "$TARGET_TEMP_DIR"
# SwiftPM can add absolute paths to its intermediate products and Xcode
# toolchains. Only the system and bundle-relative paths belong in the app.
exe="$app/Contents/MacOS/Search"
while IFS= read -r path; do
    case "$path" in
        */PackageFrameworks|*.xctoolchain/usr/lib/swift*/macosx)
            install_name_tool -delete_rpath "$path" "$exe" ;;
    esac
done < <(otool -l "$exe" | awk '/cmd LC_RPATH/{r=1; next} r && / path /{sub(/^ *path /,""); sub(/ \(offset [0-9]+\)$/,""); print; r=0}')
"$package/Scripts/xcode-embed.sh"
ditto "$bin/CefSwift_CefKit.bundle" "$app/Contents/Resources/CefSwift_CefKit.bundle"
cp "$package/LICENSE" "$app/Contents/Resources/CefSwift-LICENSE.txt"
cp "$package/Sources/CCef/LICENSE.CEF.txt" "$app/Contents/Resources/CEF-LICENSE.txt"
