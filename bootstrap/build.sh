#!/bin/sh
# Builds Osumium with nothing but Python and Node.js, checks that its compiler
# builds itself to the same bytes, and runs the tests with it.
#
#   sh bootstrap/build.sh [folder]      (the default folder is build)
#
#   1. osumium0 (Python) runs the compiler (compiler/core.os), which is
#      written in Osumium, on itself: stage1.wasm.
#   2. stage1.wasm compiles the compiler again: stage2.wasm.
#   3. stage2.wasm does it once more: stage3.wasm.
#
# The three must be the same bytes. Then stage3.wasm makes the osumium command
# (compiler/main.os), which runs programs written in Osumium, Python and C:
# osumium.wasm. tests/run.mjs runs the tests that say what Osumium means: all of
# them compiled with osumium.wasm, and tests/core with osumium0 too.
# tests/scripts.mjs runs the programs in Python and C, and tests/windows.mjs
# those with windows. tests/command.mjs and tests/docs.mjs compare what the
# command shows with what the tests and the documents say. tests/language.mjs
# tests language/, the part of Osumium that answers editors.
#
# On Linux with an x86-64 processor there is one more step: the osumium command
# as an executable file that needs neither Node.js nor anything else
# (build/osumium). The compiler as such a file must make itself and stage3.wasm
# again, byte for byte, and the programs it makes must pass the same tests.
set -eu
cd "$(dirname "$0")/.."
out=${1:-build}
mkdir -p "$out"

python3 bootstrap/osumium0.py compiler/core.os compiler/core.os "$out/stage1.wasm"
node host/run.mjs --allow "$out/stage1.wasm" compiler/core.os "$out/stage2.wasm"
node host/run.mjs --allow "$out/stage2.wasm" compiler/core.os "$out/stage3.wasm"
cmp "$out/stage1.wasm" "$out/stage2.wasm"
cmp "$out/stage2.wasm" "$out/stage3.wasm"
echo "The compiler builds itself to the same $(wc -c < "$out/stage3.wasm" | tr -d ' ') bytes."
node host/run.mjs --allow "$out/stage3.wasm" compiler/main.os "$out/osumium.wasm"

echo "Programs run by osumium0 (Python):"
node tests/run.mjs --with "python3 bootstrap/osumium0.py" core
echo "Compiled programs:"
node tests/run.mjs "$out/osumium.wasm"
echo "Taking back memory whenever that is possible:"
node tests/run.mjs "$out/osumium.wasm" --collect 1 blocks callbacks classes errors functions \
  json lists loops memory text-functions units
node tests/windows.mjs "$out/osumium.wasm" --collect 1 buttons errors fields
echo "Memory:"
node tests/memory.mjs "$out/osumium.wasm"
echo "Programs written in Python and C:"
node tests/scripts.mjs "$out/osumium.wasm"
echo "Programs with windows:"
node tests/windows.mjs "$out/osumium.wasm"
echo "What the osumium command shows:"
node tests/command.mjs "$out/osumium.wasm"
node tests/docs.mjs "$out/osumium.wasm"
echo "What Osumium tells editors:"
node tests/language.mjs "$out/stage3.wasm"

if [ "$(uname -s) $(uname -m)" = "Linux x86_64" ]; then
  node host/run.mjs --allow "$out/stage3.wasm" compiler/core.os "$out/core"
  "$out/core" compiler/core.os "$out/again.wasm"
  "$out/core" compiler/core.os "$out/again"
  cmp "$out/stage3.wasm" "$out/again.wasm"
  cmp "$out/core" "$out/again"
  rm "$out/again.wasm" "$out/again"
  echo "As an executable of $(wc -c < "$out/core" | tr -d ' ') bytes it makes the same."
  "$out/core" compiler/main.os "$out/osumium"
  echo "Programs as executables:"
  node tests/run.mjs --native "$out/osumium"
  echo "Matrices, as on processors that work on fewer numbers at once:"
  node tests/run.mjs --native "$out/osumium" --width 0 matrices
  node tests/run.mjs --native "$out/osumium" --width 1 matrices
  echo "Taking back memory at every seventh thing, and always with several threads:"
  node tests/run.mjs --native "$out/osumium" --collect blocks callbacks classes csv errors functions \
    json lists matrices memory names text-functions units
  echo "Memory:"
  node tests/memory.mjs "$out/osumium"
  OSUMIUM_THREADS=4 node tests/run.mjs --native "$out/osumium" --threads matrices
  echo "Programs written in Osumium, Python and C, run at once:"
  node tests/run.mjs --with "$out/osumium --allow" core
  node tests/scripts.mjs "$out/osumium"
  node tests/command.mjs "$out/osumium"
  node tests/docs.mjs "$out/osumium"
fi
