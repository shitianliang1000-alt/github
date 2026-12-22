#!/bin/sh
# Builds the Lang compiler with nothing but Python and Node.js, checks that
# it builds itself to the same bytes, and runs the tests with it.
#
#   sh bootstrap/build.sh [folder]      (the default folder is build)
#
#   1. lang0 (Python) runs the compiler, which is written in Lang, on
#      itself: stage1.wasm.
#   2. stage1.wasm compiles the compiler again: stage2.wasm.
#   3. stage2.wasm does it once more: stage3.wasm.
#
# The three must be the same bytes. Then tests/run.mjs runs the tests that
# say what Lang means: all of them compiled with stage3.wasm, and tests/core
# with lang0 too.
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

echo "Programs run by lang0 (Python):"
node tests/run.mjs --with "python3 bootstrap/lang0.py" core
echo "Compiled programs:"
node tests/run.mjs "$out/stage3.wasm"
