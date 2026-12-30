# Shared by the build scripts, which set root, cache, flutter and pub first.
# Prepares the container with the compilers, and the sources of native/.
# shellcheck shell=bash

say() { printf '\n== %s\n' "$*"; }

say 'Docker images'
docker build -q --target build -t warhouse-build tool/desktop

# Runs something in a container, as this user and at the same paths.
inside() {
  local image=$1
  shift
  docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -e PUB_CACHE="$pub" \
    "${mounts[@]}" -v "$root:$root" -v "$flutter:$flutter" -v "$pub:$pub" -w "$root" "$image" "$@"
}

# source <folder> <repository> <tag> <commit>
source_of() {
  local dir=$cache/src/$1
  [ -d "$dir" ] || git clone -q --depth 1 -b "$3" "$2" "$dir"
  [ "$(git -C "$dir" rev-parse HEAD)" = "$4" ] ||
    { echo "$1 is not the expected version"; exit 1; }
}

say 'Sources of the native library'
source_of libdatachannel https://github.com/paullouisageneau/libdatachannel \
  v0.25.0 af4d275e6a61ba3da7ed83dec8d2edb63f51a2bc
git -C "$cache/src/libdatachannel" submodule --quiet update --init --depth 1 \
  deps/plog deps/usrsctp deps/libjuice
source_of mbedtls https://github.com/Mbed-TLS/mbedtls \
  mbedtls-3.6.8 82e69999f91126589a28b70dd75b69fbcabe2711
git -C "$cache/src/mbedtls" submodule --quiet update --init --depth 1
if [ ! -f "$cache/src/miniaudio/miniaudio.h" ]; then
  mkdir -p "$cache/src/miniaudio"
  curl -fsSL https://raw.githubusercontent.com/mackron/miniaudio/0.11.26/miniaudio.h \
    -o "$cache/src/miniaudio/miniaudio.h"
fi
echo "6b376c7fbb1352ba1e0e432ab66069b335ea9405e45cb6c30b97ef0f3c9c3e0e  $cache/src/miniaudio/miniaudio.h" |
  sha256sum -c --quiet

