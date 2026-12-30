# Everything needed to build War House for Ubuntu, Fedora and Windows on any
# machine with Docker. Two images, see build.sh.

# Compilers and packaging. An old release on purpose: programs linked here also
# run on every newer distribution.
FROM ubuntu:22.04 AS build
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates curl git unzip xz-utils file \
      clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev \
      g++-mingw-w64-x86-64-posix nsis rpm dpkg-dev zip \
    && rm -rf /var/lib/apt/lists/*

# Runs the one Windows program the build needs, the Dart compiler for Windows.
# It wants a recent Wine.
FROM debian:trixie-slim AS wine
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      wine wine64 xvfb xauth libgl1-mesa-dri ca-certificates \
    && rm -rf /var/lib/apt/lists/*
ENV WINEDEBUG=-all
