#!/bin/sh
# Makes the bundled fonts smaller: Latin, Greek and Cyrillic, without hints.
# Other writing systems come from the system. Needs fonttools and the full fonts.
#   art/subset_fonts.sh <folder with the full .ttf files>
set -e
out=$(cd "$(dirname "$0")/../assets/fonts" && pwd)
for f in "$1"/*.ttf; do
  pyftsubset "$f" --output-file="$out/$(basename "$f")" --no-hinting --desubroutinize \
    --layout-features=kern,liga,tnum,mark,mkmk,ccmp,locl \
    --unicodes='U+0020-017F,U+0192,U+0218-021B,U+02C6-02DD,U+0300-0304,U+0306-030C,U+0327,U+0328,U+0384-03CE,U+0400-045F,U+0490,U+0491,U+1E80-1E85,U+1E9E,U+1EF2,U+1EF3,U+2010-2026,U+2030,U+2032,U+2033,U+2039,U+203A,U+2044,U+20AC,U+2116,U+2122,U+2190-2193,U+2212,U+2248,U+2260,U+2264,U+2265,U+FFFD'
done
