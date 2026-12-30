#!/bin/sh
# Makes lang-macos.dmg, the disk image for Macs with Apple silicon or Intel:
# Lang.app, and beside it the folder it is to be dragged into. This runs on a
# Mac, after bootstrap/pack.mjs has made what goes into the app:
#
#     node bootstrap/pack.mjs dist macos-arm64 macos-x64 page
#     sh bootstrap/packages/macos/pack.sh dist

set -eu

parts=$(cd -P "$(dirname "$0")" && pwd)
root=$(cd "$parts/../../.." && pwd)
dist=$(cd "$1" && pwd)
version=$(sed -n 's/^let VERSION = "\(.*\)"$/\1/p' "$root/compiler/usage.lang")

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app=$work/image/Lang.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
for file in Info.plist MacOS/Lang; do
  sed "s/@VERSION@/$version/" "$parts/$(basename "$file")" >"$app/Contents/$file"
done
chmod 755 "$app/Contents/MacOS/Lang"
cp "$root/install.sh" "$app/Contents/Resources/"
cp "$dist/lang-playground.html" "$app/Contents/Resources/playground.html"
for kind in arm64 x64; do
  cp "$dist/lang-macos-$kind.tar.gz" "$dist/lang-macos-$kind.tar.gz.sha256" "$app/Contents/Resources/"
done
node --input-type=module -e '
  import { writeFileSync } from "node:fs";
  import { pathToFileURL } from "node:url";
  const { icns } = await import(pathToFileURL(process.argv[1]));
  writeFileSync(process.argv[2], icns());
' "$root/bootstrap/packages/icon.mjs" "$app/Contents/Resources/Lang.icns"

# A signature without a name: it shows only that nothing in the app has
# changed since. macOS says that it does not know who has made it.
codesign --force --sign - "$app"
codesign --verify --strict "$app"

ln -s /Applications "$work/image/Applications"
# Now and then another program is still looking into the new image, and it
# has to be tried again.
for again in 1 2 3 4 5; do
  if hdiutil create -quiet -volname Lang -srcfolder "$work/image" -fs HFS+ \
    -format UDZO -ov "$dist/lang-macos.dmg"; then
    break
  fi
  [ "$again" != 5 ] || exit 1
  sleep 5
done
cd "$dist"
shasum -a 256 lang-macos.dmg >lang-macos.dmg.sha256
ls -l lang-macos.dmg
