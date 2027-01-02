#!/bin/sh
# Gets the certificate with which Osumium is signed for macOS, without a Mac: it
# runs on Linux too, in GitHub Codespaces for example.
#
#     sh bootstrap/packages/macos/certificate.sh request
#     sh bootstrap/packages/macos/certificate.sh finish developerID_application.cer
#
# The first makes a key, and a request that Apple answers with a certificate.
# The second puts the two together into the text of two secrets for release.yml.
# bootstrap/SIGNING.ja.md has the steps between them.
#
# Everything goes into ~/osumium-signing, outside of the repository: the key must
# never get into it.

set -eu

place=${OSUMIUM_SIGNING_DIR:-$HOME/osumium-signing}
key=$place/key.pem
request=$place/osumium.certSigningRequest
umask 077

stop() {
  echo "$1" >&2
  exit 1
}

case ${1:-} in
  request)
    mkdir -p "$place"
    [ ! -e "$key" ] || stop "There is a key already: $key"
    # Apple takes RSA keys of 2048 bits, and puts its own names into the
    # certificate.
    openssl genrsa -out "$key" 2048 2>/dev/null
    openssl req -new -key "$key" -subj "/CN=Osumium" -out "$request"
    echo "Give this file to Apple: $request"
    ;;
  finish)
    [ -e "$key" ] || stop "The key is missing. Begin with: $0 request"
    [ -r "${2:-}" ] || stop "usage: $0 finish FILE.cer"
    openssl x509 -inform DER -in "$2" -out "$place/certificate.pem" 2>/dev/null ||
      openssl x509 -in "$2" -out "$place/certificate.pem" 2>/dev/null ||
      stop "$2 is not a certificate"
    [ "$(openssl x509 -in "$place/certificate.pem" -noout -pubkey)" = "$(openssl pkey -in "$key" -pubout)" ] ||
      stop "$2 belongs to another key"
    subject=$(openssl x509 -in "$place/certificate.pem" -noout -subject)
    case $subject in
      *"Developer ID Application: "*) ;;
      *) stop "This is another kind of certificate ($subject). It must be 'Developer ID Application'" ;;
    esac
    password=$(openssl rand -hex 24)
    printf %s "$password" >"$place/MACOS_CERTIFICATE_PASSWORD.txt"
    # The older ciphers are those that macOS can read.
    openssl pkcs12 -export -inkey "$key" -in "$place/certificate.pem" -out "$place/certificate.p12" \
      -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 \
      -passout "file:$place/MACOS_CERTIFICATE_PASSWORD.txt"
    openssl base64 -A -in "$place/certificate.p12" >"$place/MACOS_CERTIFICATE.txt"
    rm -f "$place/certificate.p12"
    echo "The secrets MACOS_CERTIFICATE and MACOS_CERTIFICATE_PASSWORD are the text of these files:"
    echo "$place/MACOS_CERTIFICATE.txt"
    echo "$place/MACOS_CERTIFICATE_PASSWORD.txt"
    openssl x509 -in "$place/certificate.pem" -noout -enddate | sed 's/notAfter=/The certificate is good until /'
    ;;
  *) stop "usage: $0 request | finish FILE.cer" ;;
esac
