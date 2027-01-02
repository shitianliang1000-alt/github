#!/bin/sh
# Makes osumium-macos.dmg, the disk image for Macs with Apple silicon or Intel:
# Osumium.app, and beside it the folder it is to be dragged into. This runs on a
# Mac, after bootstrap/pack.mjs has made what goes into the app:
#
#     node bootstrap/pack.mjs dist macos-arm64 macos-x64 page
#     sh bootstrap/packages/macos/pack.sh dist
#
# Who signs is in environment variables, which release.yml takes from the
# secrets on GitHub (bootstrap/SIGNING.ja.md says where they come from):
#
#     MACOS_CERTIFICATE            a "Developer ID Application" certificate and
#                                  its key, as a .p12 file written in Base64
#     MACOS_CERTIFICATE_PASSWORD   the password of that file
#     APPLE_API_KEY                a team key for App Store Connect, the text of
#                                  the .p8 file, with which Apple is asked to
#                                  check the image (notarization)
#     APPLE_API_KEY_ID, APPLE_API_ISSUER
#
# With none of them the app gets a signature without a name, as it always had.
# With only some of them, or when Apple says no, this stops: a release is never
# unsigned by accident. OSUMIUM_SIGN_TRIAL=1 signs with a certificate that is
# made on the spot and that nobody trusts, and asks Apple for nothing.
#
# If there was something to sign with, dist/signed-macos.txt says so to
# release.yml. It is not for anyone to download.

set -eu

parts=$(cd -P "$(dirname "$0")" && pwd)
root=$(cd "$parts/../../.." && pwd)
dist=$(cd "$1" && pwd)
version=$(sed -n 's/^let VERSION = "\(.*\)"$/\1/p' "$root/compiler/usage.os")

signer=
missing=
for name in MACOS_CERTIFICATE MACOS_CERTIFICATE_PASSWORD APPLE_API_KEY APPLE_API_KEY_ID APPLE_API_ISSUER; do
  eval "value=\${$name:-}"
  if [ -n "$value" ]; then signer=real; else missing="$missing $name"; fi
done
unset value
if [ -n "$signer" ] && [ -n "$missing" ]; then
  echo "to sign for macOS, these must be set too:$missing" >&2
  exit 1
fi
if [ -z "$signer" ] && [ "${OSUMIUM_SIGN_TRIAL:-}" = 1 ]; then signer=trial; fi
echo "Signing for macOS: ${signer:-no}"
rm -f "$dist/signed-macos.txt"

work=$(mktemp -d)
keychain=$work/signing.keychain-db
clean() {
  [ ! -e "$keychain" ] || security delete-keychain "$keychain" || true
  rm -rf "$work"
}
trap clean EXIT

# Puts the certificate and its key into a keychain that is there only for
# this, and its name into $identity.
open_keychain() {
  (
    umask 077
    if [ "$signer" = real ]; then
      printf %s "$MACOS_CERTIFICATE" | tr -d ' \n\r' | openssl base64 -d -A >"$work/certificate.p12"
    else
      MACOS_CERTIFICATE_PASSWORD=trial
      cat >"$work/trial.cnf" <<'END'
[req]
distinguished_name = name
x509_extensions = use
prompt = no
[name]
CN = Osumium trial
[use]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
END
      openssl req -x509 -newkey rsa:2048 -nodes -days 2 -config "$work/trial.cnf" \
        -keyout "$work/trial.key" -out "$work/trial.crt" 2>/dev/null
      # The older ciphers are those that `security` can read.
      openssl pkcs12 -export -inkey "$work/trial.key" -in "$work/trial.crt" -out "$work/certificate.p12" \
        -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 -passout pass:trial
    fi
    password=$(openssl rand -hex 16)
    security create-keychain -p "$password" "$keychain"
    security set-keychain-settings -lut 21600 "$keychain"
    security unlock-keychain -p "$password" "$keychain"
    security import "$work/certificate.p12" -k "$keychain" -f pkcs12 -P "$MACOS_CERTIFICATE_PASSWORD" \
      -T /usr/bin/codesign >/dev/null
    if [ "$signer" = real ]; then
      # The certificate of Apple that stands between this one and the root, in
      # case the Mac does not have it: https://www.apple.com/certificateauthority/
      curl -fsSL --retry 3 -o "$work/apple.cer" https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer
      security import "$work/apple.cer" -k "$keychain" >/dev/null
    fi
    # So that codesign may use the key without a window that asks.
    security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
  )
  rm -f "$work/certificate.p12" "$work/trial.key"
  # codesign looks for the other certificates of the chain in this list.
  security list-keychains -d user | tr -d '"' | {
    set -- "$keychain"
    while read -r other; do set -- "$@" "$other"; done
    security list-keychains -d user -s "$@"
  }
  found=$(security find-identity -p codesigning "$keychain" | sed -n 's/^ *1) \([0-9A-F]\{40\}\) "\(.*\)".*/\1 \2/p' | sed -n 1p)
  identity=${found%% *}
  case $signer.${found#* } in
    real."Developer ID Application: "* | trial."Osumium trial") ;;
    real.*)
      echo "MACOS_CERTIFICATE must be a \"Developer ID Application\" certificate, together with its key" >&2
      exit 1
      ;;
    *)
      echo "there is no certificate in the keychain" >&2
      exit 1
      ;;
  esac
}

# sign FILE OPTION …
sign() {
  file=$1
  shift
  if [ "$signer" = real ]; then
    codesign --force --timestamp --sign "$identity" --keychain "$keychain" "$@" "$file"
  else
    codesign --force --timestamp=none --sign "$identity" --keychain "$keychain" "$@" "$file"
  fi
}

app=$work/image/Osumium.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
for file in Info.plist MacOS/Osumium; do
  sed "s/@VERSION@/$version/" "$parts/$(basename "$file")" >"$app/Contents/$file"
done
chmod 755 "$app/Contents/MacOS/Osumium"
cp "$root/install.sh" "$app/Contents/Resources/"
cp "$dist/osumium-playground.html" "$app/Contents/Resources/playground.html"
for kind in arm64 x64; do
  cp "$dist/osumium-macos-$kind.tar.gz" "$dist/osumium-macos-$kind.tar.gz.sha256" "$app/Contents/Resources/"
done
node --input-type=module -e '
  import { writeFileSync } from "node:fs";
  import { pathToFileURL } from "node:url";
  const { icns } = await import(pathToFileURL(process.argv[1]));
  writeFileSync(process.argv[2], icns());
' "$root/bootstrap/packages/icon.mjs" "$app/Contents/Resources/Osumium.icns"

if [ -n "$signer" ]; then
  open_keychain
  # The app is a script, and the Node.js in the archives is signed by those who
  # make it, in the way that Apple asks for. So there is one thing to sign.
  sign "$app" --options runtime
else
  # A signature without a name: it shows only that nothing in the app has
  # changed since. macOS says that it does not know who has made it.
  codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"

ln -s /Applications "$work/image/Applications"
# Now and then another program is still looking into the new image, and it
# has to be tried again.
for again in 1 2 3 4 5; do
  if hdiutil create -quiet -volname Osumium -srcfolder "$work/image" -fs HFS+ \
    -format UDZO -ov "$dist/osumium-macos.dmg"; then
    break
  fi
  [ "$again" != 5 ] || exit 1
  sleep 5
done

if [ -n "$signer" ]; then
  image=$dist/osumium-macos.dmg
  sign "$image"
  codesign --verify --strict "$image"
fi
if [ "$signer" = real ]; then
  (umask 077 && printf '%s\n' "$APPLE_API_KEY" >"$work/key.p8")
  apple() {
    what=$1
    shift
    xcrun notarytool "$what" "$@" --key "$work/key.p8" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER"
  }
  # Apple looks through the image and everything in it, most often within a few
  # minutes, and answers with a ticket.
  apple submit "$image" --wait --timeout 1h --output-format json >"$work/answer.json" || true
  answer() { plutil -extract "$1" raw -o - "$work/answer.json" 2>/dev/null || true; }
  if [ "$(answer status)" != Accepted ]; then
    echo "Apple has not accepted the disk image:" >&2
    cat "$work/answer.json" >&2
    [ -z "$(answer id)" ] || apple log "$(answer id)" >&2 || true
    exit 1
  fi
  # With the ticket in the image, a Mac need not ask Apple for it.
  xcrun stapler staple "$image"
  xcrun stapler validate "$image"
fi
[ -z "$signer" ] || echo "$signer" >"$dist/signed-macos.txt"

cd "$dist"
shasum -a 256 osumium-macos.dmg >osumium-macos.dmg.sha256
ls -l osumium-macos.dmg
