#!/bin/bash
# Builds native/ for one system. Runs inside the container of build.sh.
#   build_native.sh <linux|windows|android-ABI>
# Android also needs NDK, the folder of the Android NDK.
set -euo pipefail
target=$1
root=$(cd "$(dirname "$0")/../.." && pwd)
cache=$root/build/desktop-cache
work=$cache/work-$target
flags=(-G Ninja -DCMAKE_BUILD_TYPE=MinSizeRel -DCMAKE_POLICY_DEFAULT_CMP0077=NEW)
if [ "$target" = windows ]; then
  flags+=(-DCMAKE_TOOLCHAIN_FILE="$root/tool/desktop/mingw.cmake")
elif [[ $target = android-* ]]; then
  flags+=(-DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake"
    -DANDROID_ABI="${target#android-}" -DANDROID_PLATFORM=android-24
    -DANDROID_STL=c++_static)
fi
# Everything that includes the headers of Mbed TLS has to agree on these.
defines="-DMBEDTLS_SSL_DTLS_SRTP -DMBEDTLS_THREADING_C -DMBEDTLS_THREADING_PTHREAD"
flags+=("-DCMAKE_C_FLAGS=$defines" "-DCMAKE_CXX_FLAGS=$defines")

cmake -S "$cache/src/mbedtls" -B "$work/mbedtls" "${flags[@]}" \
  -DENABLE_PROGRAMS=OFF -DENABLE_TESTING=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
  -DGEN_FILES=OFF -DCMAKE_INSTALL_PREFIX="$work/prefix"
cmake --build "$work/mbedtls" --target install
cmake -S "$root/native" -B "$work/native" "${flags[@]}" \
  -DDEPS="$cache/src" -DCMAKE_PREFIX_PATH="$work/prefix" \
  -DCMAKE_FIND_ROOT_PATH="$work/prefix"
cmake --build "$work/native"
mkdir -p "$cache/native/$target"
cp "$work/native/"*warhouse_native.{so,dll} "$cache/native/$target/" 2>/dev/null || true
ls -l "$cache/native/$target"

{
  echo 'War House contains these libraries. Their sources, unchanged:'
  echo '  https://github.com/paullouisageneau/libdatachannel (v0.25.0, with libjuice, usrsctp and plog)'
  echo '  https://github.com/Mbed-TLS/mbedtls (3.6.8)'
  echo '  https://github.com/mackron/miniaudio (0.11.26)'
  for name in libdatachannel libdatachannel/deps/libjuice libdatachannel/deps/usrsctp \
    libdatachannel/deps/plog mbedtls; do
    printf '\n\n======== %s ========\n\n' "$(basename "$name")"
    cat "$cache/src/$name"/LICENSE*
  done
  printf '\n\n======== miniaudio ========\n\n'
  sed -n '/^This software is available as a choice/,$p' "$cache/src/miniaudio/miniaudio.h"
} > "$cache/native/$target/LICENSES.txt"
