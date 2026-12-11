#!/usr/bin/env bash
# Runs a command on the Linux build machine (linux.Dockerfile) with port/
# at /port: `port/tools/linux.sh cargo build -p savannah-linux`. The build
# and the crates it downloads live in volumes of their own, so a Mac's
# target/ never holds Linux objects. `--gui` runs it under a display with
# no screen (Xvfb) and a session bus, as CI's ubuntu-latest job does.
set -euo pipefail
port="$(cd "$(dirname "$0")/.." && pwd)"
gui=()
if [ "${1:-}" = --gui ]; then shift; gui=(dbus-run-session -- xvfb-run -a -s "-screen 0 1280x800x24"); fi
# Docker has no user namespaces for WebKit's bubblewrap sandbox, so the
# page processes run without it here, and only here.
exec docker run --rm -i -v "$port:/port" \
  -v savannah-cargo-registry:/usr/local/cargo/registry \
  -v savannah-target:/target -e CARGO_TARGET_DIR=/target \
  -e WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1 -e LIBGL_ALWAYS_SOFTWARE=1 \
  savannah-linux ${gui[@]+"${gui[@]}"} "$@"
