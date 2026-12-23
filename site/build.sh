#!/bin/sh
# Builds savannah's homepage into site/dist: ./site/build.sh [ADDRESS]
# Needs Rust with wasm32-unknown-unknown, wasm-bindgen-cli 0.2.130, Python 3 and gh.
set -eu
cd "$(dirname "$0")"
cargo build --release --target wasm32-unknown-unknown
rm -rf dist
mkdir dist
wasm-bindgen --target web --no-typescript --out-dir dist target/wasm32-unknown-unknown/release/savannah_site.wasm
if command -v bunx >/dev/null; then
  bunx --bun -p binaryen@latest wasm-opt -Os --enable-bulk-memory --enable-reference-types --enable-nontrapping-float-to-int --enable-sign-ext --enable-mutable-globals --enable-multivalue dist/savannah_site_bg.wasm -o dist/s.wasm 2>/dev/null && mv dist/s.wasm dist/savannah_site_bg.wasm || rm -f dist/s.wasm
fi
cp -R assets style.css licences.txt dist/
python3 make.py ${1:-}
ls -l dist/*.wasm
