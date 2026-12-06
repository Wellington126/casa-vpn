#!/bin/bash
set -e
mkdir -p /dev/net; [ -c /dev/net/tun ] || mknod /dev/net/tun c 10 200
# Sem CLIENT_NAME, executa o comando passado (ex.: sleep infinity)
if [ -z "${CLIENT_NAME:-}" ]; then exec "$@"; fi
echo "[+] Aguardando certificados de $CLIENT_NAME..."
until [ -f /certs/$CLIENT_NAME.key ] && [ -f /certs/ca.crt ] && [ -f /certs/ta.key ]; do sleep 1; done
exec openvpn --config /etc/openvpn/client.conf \
  --ca /certs/ca.crt --cert /certs/$CLIENT_NAME.crt --key /certs/$CLIENT_NAME.key \
  --tls-crypt /certs/ta.key
