#!/bin/sh
# Prints the text of a release, out of release.md:
#
#     sh bootstrap/packages/notes.sh v0.2.0 OWNER/REPOSITORY dist
#
# A line that begins with @windows-signed@, @windows-unsigned@, @macos-signed@ or
# @macos-unsigned@ is only there when that is so for what is in dist, where
# pack.mjs and macos/pack.sh leave a file that says it.

set -eu

state() {
  if [ -e "$dist/signed-$1.txt" ]; then echo signed; else echo unsigned; fi
}

dist=$3
sed -e "s/^@windows-$(state windows)@ //; /^@windows-/d" \
  -e "s/^@macos-$(state macos)@ //; /^@macos-/d" \
  -e "s|@TAG@|$1|g; s|@REPO@|$2|g" \
  "$(dirname "$0")/release.md"
