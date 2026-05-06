#!/usr/bin/env bash
# Generate a self-signed wildcard cert for *.localhost (and localhost).
# Used at image build time to bake a default cert. mkcert can override at
# runtime by dropping cert.pem/key.pem into ./certs/.
set -euo pipefail

DEST="${1:-/etc/apache2/ssl}"
mkdir -p "$DEST"

if [[ -f "$DEST/cert.pem" && -f "$DEST/key.pem" ]]; then
    echo "[gen-cert] cert already present in $DEST, skipping"
    exit 0
fi

CONF="$(mktemp)"
cat > "$CONF" <<'EOF'
[ req ]
default_bits        = 2048
prompt              = no
default_md          = sha256
req_extensions      = req_ext
distinguished_name  = dn

[ dn ]
C  = US
ST = Local
L  = Local
O  = PHP-Sandbox
CN = *.localhost

[ req_ext ]
subjectAltName = @alt_names

[ alt_names ]
DNS.1 = *.localhost
DNS.2 = localhost
IP.1  = 127.0.0.1
IP.2  = ::1
EOF

openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
    -keyout "$DEST/key.pem" -out "$DEST/cert.pem" \
    -config "$CONF" -extensions req_ext

rm -f "$CONF"
chmod 644 "$DEST/cert.pem"
chmod 600 "$DEST/key.pem"
echo "[gen-cert] wrote $DEST/cert.pem + $DEST/key.pem"
