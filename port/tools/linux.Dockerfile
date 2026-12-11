# The Linux shell's build and probe machine, for whoever works on the port
# from a Mac or Windows: Ubuntu 24.04 (what CI's ubuntu-latest is), GTK 4,
# libadwaita, WebKitGTK 6 and a display server with no screen (Xvfb), so a
# window can be opened, loaded and photographed without one.
#
#   docker build -t savannah-linux -f port/tools/linux.Dockerfile port/tools
#   port/tools/linux.sh cargo test --workspace
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential pkg-config ca-certificates curl git python3 \
      libgtk-4-dev libadwaita-1-dev libwebkitgtk-6.0-dev \
      xvfb xauth dbus-x11 imagemagick fonts-dejavu-core \
      gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
    && rm -rf /var/lib/apt/lists/*

# Rust as rustup installs it everywhere else, with clippy for the milestone gate.
ENV RUSTUP_HOME=/usr/local/rustup CARGO_HOME=/usr/local/cargo PATH=/usr/local/cargo/bin:$PATH
RUN curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --component clippy,rustfmt \
    && chmod -R a+w $RUSTUP_HOME $CARGO_HOME

WORKDIR /port
