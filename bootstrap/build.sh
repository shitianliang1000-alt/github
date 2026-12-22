#!/bin/sh
# Builds the Lang compiler with nothing but Python and Node.js, checks that
# it builds itself to the same bytes, and runs the core tests with it.
#
#   sh bootstrap/build.sh [folder]      (the default folder is build)
#
#   1. lang0 (Python) runs the compiler, which is written in Lang, on
#      itself: stage1.wasm.
#   2. stage1.wasm compiles the compiler again: stage2.wasm.
#   3. stage2.wasm does it once more: stage3.wasm.
#
# The three must be the same bytes. Then each program in tests/core is run
# by lang0, and compiled with stage3.wasm and run, each in a folder of its
# own, and both outputs are compared with the .out file next to it.
set -eu
cd "$(dirname "$0")/.."
out=${1:-build}
mkdir -p "$out"

python3 bootstrap/lang0.py compiler/main.lang compiler/main.lang "$out/stage1.wasm"
node host/run.mjs "$out/stage1.wasm" compiler/main.lang "$out/stage2.wasm"
node host/run.mjs "$out/stage2.wasm" compiler/main.lang "$out/stage3.wasm"
cmp "$out/stage1.wasm" "$out/stage2.wasm"
cmp "$out/stage2.wasm" "$out/stage3.wasm"
echo "The compiler builds itself to the same $(wc -c < "$out/stage3.wasm" | tr -d ' ') bytes."

# Each test runs in a folder of its own, where it may write files.
root=$(pwd)
mkdir -p "$out/work"
work=$(cd "$out/work" && pwd)
failed=0
for t in tests/core/*.lang; do
  name=$(basename "$t" .lang)
  want="$root/${t%.lang}.out"
  node host/run.mjs "$out/stage3.wasm" "$t" "$work/$name.wasm"
  mkdir -p "$work/$name.lang0" "$work/$name.wasm.run"
  (cd "$work/$name.lang0" && python3 "$root/bootstrap/lang0.py" "$root/$t") \
    > "$work/$name.lang0.txt" 2>&1 || true
  (cd "$work/$name.wasm.run" && node "$root/host/run.mjs" "$work/$name.wasm") \
    > "$work/$name.wasm.txt" 2>&1 || true
  for got in "$work/$name.lang0.txt" "$work/$name.wasm.txt"; do
    if cmp -s "$want" "$got"; then
      echo "ok    $name ($(basename "$got" .txt | sed "s/^$name\.//"))"
    else
      echo "FAIL  $name ($(basename "$got" .txt | sed "s/^$name\.//")): $got"
      diff "$want" "$got" || true
      failed=1
    fi
  done
done
exit $failed
