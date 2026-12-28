#!/bin/sh
# Builds Lang with nothing but Python and Node.js, checks that its compiler
# builds itself to the same bytes, and runs the tests with it.
#
#   sh bootstrap/build.sh [folder]      (the default folder is build)
#
#   1. lang0 (Python) runs the compiler (compiler/core.lang), which is
#      written in Lang, on itself: stage1.wasm.
#   2. stage1.wasm compiles the compiler again: stage2.wasm.
#   3. stage2.wasm does it once more: stage3.wasm.
#
# The three must be the same bytes. Then stage3.wasm makes the lang command
# (compiler/main.lang), which runs programs written in Lang, Python and C:
# lang.wasm. tests/run.mjs runs the tests that say what Lang means: all of
# them compiled with lang.wasm, and tests/core with lang0 too.
# tests/scripts.mjs runs the programs in Python and C, and tests/windows.mjs
# those with windows. tests/command.mjs and tests/docs.mjs compare what the
# command shows with what the tests and the documents say. tests/language.mjs
# tests language/, the part of Lang that answers editors.
#
# On Linux with an x86-64 processor there is one more step: the lang command
# as an executable file that needs neither Node.js nor anything else
# (build/lang). The compiler as such a file must make itself and stage3.wasm
# again, byte for byte, and the programs it makes must pass the same tests.
set -eu
cd "$(dirname "$0")/.."
out=${1:-build}
mkdir -p "$out"

python3 bootstrap/lang0.py compiler/core.lang compiler/core.lang "$out/stage1.wasm"
node host/run.mjs --allow "$out/stage1.wasm" compiler/core.lang "$out/stage2.wasm"
node host/run.mjs --allow "$out/stage2.wasm" compiler/core.lang "$out/stage3.wasm"
cmp "$out/stage1.wasm" "$out/stage2.wasm"
cmp "$out/stage2.wasm" "$out/stage3.wasm"
echo "The compiler builds itself to the same $(wc -c < "$out/stage3.wasm" | tr -d ' ') bytes."
node host/run.mjs --allow "$out/stage3.wasm" compiler/main.lang "$out/lang.wasm"

echo "Programs run by lang0 (Python):"
node tests/run.mjs --with "python3 bootstrap/lang0.py" core
echo "Compiled programs:"
node tests/run.mjs "$out/lang.wasm"
echo "Taking back memory whenever that is possible:"
node tests/run.mjs "$out/lang.wasm" --collect 1 blocks callbacks classes errors functions \
  json lists loops memory text-functions units
node tests/windows.mjs "$out/lang.wasm" --collect 1 buttons errors fields
echo "Memory:"
node tests/memory.mjs "$out/lang.wasm"
echo "Programs written in Python and C:"
node tests/scripts.mjs "$out/lang.wasm"
echo "Programs with windows:"
node tests/windows.mjs "$out/lang.wasm"
echo "What the lang command shows:"
node tests/command.mjs "$out/lang.wasm"
node tests/docs.mjs "$out/lang.wasm"
echo "What Lang tells editors:"
node tests/language.mjs "$out/stage3.wasm"

if [ "$(uname -s) $(uname -m)" = "Linux x86_64" ]; then
  node host/run.mjs --allow "$out/stage3.wasm" compiler/core.lang "$out/core"
  "$out/core" compiler/core.lang "$out/again.wasm"
  "$out/core" compiler/core.lang "$out/again"
  cmp "$out/stage3.wasm" "$out/again.wasm"
  cmp "$out/core" "$out/again"
  rm "$out/again.wasm" "$out/again"
  echo "As an executable of $(wc -c < "$out/core" | tr -d ' ') bytes it makes the same."
  "$out/core" compiler/main.lang "$out/lang"
  echo "Programs as executables:"
  node tests/run.mjs --native "$out/lang"
  echo "Matrices, as on processors that work on fewer numbers at once:"
  node tests/run.mjs --native "$out/lang" --width 0 matrices
  node tests/run.mjs --native "$out/lang" --width 1 matrices
  echo "Taking back memory at every seventh thing, and always with several threads:"
  node tests/run.mjs --native "$out/lang" --collect blocks callbacks classes csv errors functions \
    json lists matrices memory names text-functions units
  echo "Memory:"
  node tests/memory.mjs "$out/lang"
  LANG_THREADS=4 node tests/run.mjs --native "$out/lang" --threads matrices
  echo "Programs written in Lang, Python and C, run at once:"
  node tests/run.mjs --with "$out/lang --allow" core
  node tests/scripts.mjs "$out/lang"
  node tests/command.mjs "$out/lang"
  node tests/docs.mjs "$out/lang"
fi
