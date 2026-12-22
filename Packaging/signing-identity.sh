#!/bin/bash
# Creates the self-signed certificate that signs releases, and tells the app to
# accept updates signed with it. Run once. Optional argument: a keychain to use.
set -euo pipefail
name="CompleteType Release"
keychain="${1:-$(security login-keychain | tr -d ' "')}"
if security find-certificate -c "$name" "$keychain" >/dev/null 2>&1; then
  echo "\"$name\" already exists in $keychain. Replacing it would stop installed copies from updating." >&2
  exit 1
fi
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT; umask 077
/usr/bin/openssl req -x509 -newkey rsa:3072 -nodes -days 7300 -sha256 \
  -keyout "$work/key.pem" -out "$work/cert.pem" -config /dev/stdin 2>/dev/null <<CONF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $name
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF
pass=$(/usr/bin/openssl rand -hex 16)
/usr/bin/openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" -name "$name" -out "$work/id.p12" -passout "pass:$pass"
security import "$work/id.p12" -k "$keychain" -P "$pass" -T /usr/bin/codesign >/dev/null
hash=$(/usr/bin/openssl x509 -in "$work/cert.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
rule="identifier \"com.completetype.CompleteType\" and certificate leaf = H\"$hash\""
plist="$(dirname "$0")/Info.plist"
plutil -replace CTUpdateRequirement -string "$rule" "$plist"
# A damaged rule would make every update fail, so check what was written.
csreq -r "=$(plutil -extract CTUpdateRequirement raw "$plist")" -t >/dev/null
echo "Created \"$name\" ($hash). Back it up: Keychain Access > My Certificates > Export."
