#!/bin/sh
# Build a7 III ARM helper .so files from source with ziglang (no libc).
set -e
RE="$(cd "$(dirname "$0")/.." && pwd)"  # repo root
PY="python3"  # needs: pip install ziglang
SRC="${1:?usage: build.sh <source.c> <out.so> [-DMODE_APPLY=1]}"
OUT="${2:?missing out.so}"
shift 2
"$PY" -m ziglang cc \
  -target arm-linux-gnueabi -mcpu=cortex_a5 -marm -mno-unaligned-access \
  -std=gnu11 -Os -Wall -Wextra -Werror -fPIC -shared -nostdlib -ffreestanding \
  -fno-builtin -fno-stack-protector -fno-asynchronous-unwind-tables \
  -fno-unwind-tables -fvisibility=hidden -fomit-frame-pointer \
  -Wl,-soname,libJit.so -Wl,--no-undefined -Wl,--build-id=none -g0 -s \
  "$@" "$SRC" -o "$OUT"
echo "built $OUT"
