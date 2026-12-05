#!/usr/bin/env bash
# Creates a self-signed code signing certificate in the login keychain.
# A stable signature lets macOS keep the app's permissions (microphone, calendar,
# accessibility, audio capture) across rebuilds. The certificate is only valid on this Mac.
set -euo pipefail
NAME="Teams Recorder Local Signing"

if security find-identity -p codesigning | grep -q "$NAME"; then
    echo "Certificate '$NAME' already exists."
    exit 0
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cat > "$WORK/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF

openssl req -x509 -newkey rsa:2048 -nodes -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -days 3650 -config "$WORK/cert.cnf"
openssl pkcs12 -export -legacy -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -out "$WORK/id.p12" -passout pass:temp
security import "$WORK/id.p12" -k ~/Library/Keychains/login.keychain-db -P temp -T /usr/bin/codesign
echo "Created '$NAME'."
