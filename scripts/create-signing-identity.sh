#!/bin/sh
#
# Creates a self-signed code signing certificate named "MarkdownViewer Dev" in
# the login keychain.
#
# Why this matters: `codesign --sign -` (ad-hoc) has no certificate, so the
# app's designated requirement degrades to the binary's CDHash alone. The
# CDHash changes with every build, so LaunchServices and TCC treat each rebuild
# as a different application and drop the File > Open Recent list and any
# privacy grants. Signing with a certificate makes the requirement
#   identifier "com.local.MarkdownViewer" and certificate leaf = H"..."
# which stays constant across rebuilds.
#
# Idempotent: does nothing if the identity already exists.
#
set -eu

IDENTITY_NAME="${IDENTITY_NAME:-MarkdownViewer Dev}"
P12_PASSWORD="markdownviewer"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -p codesigning -v | grep -q "\"$IDENTITY_NAME\""; then
    echo "Code signing identity '$IDENTITY_NAME' already exists."
    exit 0
fi

WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

echo "Creating self-signed code signing identity '$IDENTITY_NAME'..."

cat > "$WORKDIR/codesign.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = codesign
prompt = no

[dn]
CN = $IDENTITY_NAME

[codesign]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF

openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
    -keyout "$WORKDIR/key.pem" -out "$WORKDIR/cert.pem" \
    -config "$WORKDIR/codesign.cnf" >/dev/null 2>&1

# macOS Security rejects OpenSSL 3's default PKCS#12 MAC/KDF
# ("MAC verification failed during PKCS12 import"), so export with the
# legacy algorithms it does understand.
openssl pkcs12 -export -legacy -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1 \
    -in "$WORKDIR/cert.pem" -inkey "$WORKDIR/key.pem" \
    -out "$WORKDIR/id.p12" -name "$IDENTITY_NAME" -passout "pass:$P12_PASSWORD" >/dev/null

# -A lets codesign use the private key without an interactive prompt. The key
# is a local development key with no authority; it is not a trust anchor for
# anything except this app's identity.
security import "$WORKDIR/id.p12" -k "$KEYCHAIN" -P "$P12_PASSWORD" -A >/dev/null

# A self-signed certificate is only usable for signing once it is trusted for
# code signing in the user's trust settings.
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$WORKDIR/cert.pem"

echo "Done. Verify with: security find-identity -p codesigning -v"
