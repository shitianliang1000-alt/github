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
# with lang0 too. tests/language.mjs tests language/, the part of Lang that
# answers editors.
#
# On Linux with an x86-64 processor there is one more step: the compiler as
# an executable file that needs neither Node.js nor anything else
# (build/lang). It must make itself and stage3.wasm again, byte for byte,
# and the programs it makes must pass the same tests.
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
echo "What Lang tells editors:"
node tests/language.mjs "$out/stage3.wasm"

if [ "$(uname -s) $(uname -m)" = "Linux x86_64" ]; then
  node host/run.mjs "$out/stage3.wasm" compiler/main.lang "$out/lang"
  "$out/lang" compiler/main.lang "$out/again.wasm"
  "$out/lang" compiler/main.lang "$out/again"
  cmp "$out/stage3.wasm" "$out/again.wasm"
  cmp "$out/lang" "$out/again"
  rm "$out/again.wasm" "$out/again"
  echo "As an executable of $(wc -c < "$out/lang" | tr -d ' ') bytes it makes the same."
  echo "Programs as executables:"
  node tests/run.mjs --native "$out/lang"
  echo "Matrices, as on processors that work on fewer numbers at once:"
  node tests/run.mjs --native "$out/lang" --width 0 matrices
  node tests/run.mjs --native "$out/lang" --width 1 matrices
  echo "And taking back matrices at every chance, and always with several threads:"
  node tests/run.mjs --native "$out/lang" --collect matrices
  LANG_THREADS=4 node tests/run.mjs --native "$out/lang" --threads matrices
fi

