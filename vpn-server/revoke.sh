#!/bin/bash
# uso: revoke.sh <nome-do-cliente>
set -euo pipefail
export EASYRSA_PKI=/pki/pki EASYRSA_BATCH=1
/usr/share/easy-rsa/easyrsa revoke "$1"
/usr/share/easy-rsa/easyrsa gen-crl
chmod 644 /pki/pki/crl.pem
echo "[+] Certificado de '$1' revogado."
