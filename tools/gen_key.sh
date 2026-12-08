#!/usr/bin/env bash
# Generate a Connect IQ developer key OUTSIDE the repository.
# Keep this key safe and backed up: Store updates must be signed with the same key.
set -euo pipefail
KEY_DIR="${CIQ_KEY_DIR:-$HOME/.garmin-keys}"
mkdir -p "$KEY_DIR"
chmod 700 "$KEY_DIR"
if [[ -f "$KEY_DIR/developer_key.der" ]]; then
    echo "Key already exists: $KEY_DIR/developer_key.der (not overwriting)"
    exit 0
fi
openssl genrsa -out "$KEY_DIR/developer_key.pem" 4096
openssl pkcs8 -topk8 -inform PEM -outform DER \
    -in "$KEY_DIR/developer_key.pem" -out "$KEY_DIR/developer_key.der" -nocrypt
chmod 600 "$KEY_DIR"/developer_key.*
echo "Created $KEY_DIR/developer_key.der"
