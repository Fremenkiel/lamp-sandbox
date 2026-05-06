#!/usr/bin/env bash
# Container entrypoint:
#   1. Pick the active SSL cert: prefer ./certs (mounted at /certs) if present,
#      else fall back to baked-in /etc/apache2/ssl/cert.pem.
#   2. Hand off to apache2-foreground.
set -euo pipefail

ACTIVE_CRT=/etc/apache2/ssl/active-cert.pem
ACTIVE_KEY=/etc/apache2/ssl/active-key.pem

if [[ -f /certs/cert.pem && -f /certs/key.pem ]]; then
    echo "[entrypoint] using mounted cert from /certs (mkcert override)"
    cp /certs/cert.pem "$ACTIVE_CRT"
    cp /certs/key.pem  "$ACTIVE_KEY"
else
    echo "[entrypoint] using baked-in self-signed *.localhost cert"
    cp /etc/apache2/ssl/cert.pem "$ACTIVE_CRT"
    cp /etc/apache2/ssl/key.pem  "$ACTIVE_KEY"
fi
chmod 644 "$ACTIVE_CRT"
chmod 600 "$ACTIVE_KEY"

# Make sure log dir exists (bind-mounted from host).
mkdir -p /var/log/apache2
touch /var/log/apache2/error.log /var/log/apache2/access.log /var/log/apache2/php_error.log /var/log/apache2/xdebug.log || true

exec "$@"
