#!/bin/bash
set -euo pipefail
export EASYRSA_PKI=/pki/pki EASYRSA_BATCH=1
EASYRSA=/usr/share/easy-rsa/easyrsa
CLIENTES="dono invasor"

mkdir -p /var/log/openvpn /certs /dev/net
[ -c /dev/net/tun ] || mknod /dev/net/tun c 10 200

# 1) PKI (só marca como pronta ao terminar tudo)
if [ ! -f /pki/.done ]; then
  echo "[+] Gerando PKI..."
  rm -rf /pki/pki /pki/ta.key
  $EASYRSA init-pki
  EASYRSA_REQ_CN="Casa-VPN-CA" $EASYRSA build-ca nopass
  $EASYRSA build-server-full server nopass
  for c in $CLIENTES; do $EASYRSA build-client-full "$c" nopass; done
  $EASYRSA gen-crl
  openvpn --genkey secret /pki/ta.key
  touch /pki/.done
fi

# 2) Entrega aos clientes (nunca a chave do servidor!)
cp /pki/pki/ca.crt /pki/ta.key /certs/
for c in $CLIENTES; do
  cp /pki/pki/issued/$c.crt /pki/pki/private/$c.key /certs/
done
chmod 644 /certs/*.key /certs/ta.key   # simulação: clientes em outros containers leem o volume
chmod 644 /pki/pki/crl.pem

# 3) Firewall: política padrão DROP no encaminhamento
iptables -F FORWARD
iptables -P FORWARD DROP
iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
for porta in 8123 3306 554 5201; do
  iptables -A FORWARD -i tun0 -d 10.20.0.0/24 -p tcp --dport $porta -j ACCEPT
done
iptables -A FORWARD -i tun0 -d 10.20.0.0/24 -p icmp -j ACCEPT
iptables -t nat -F POSTROUTING
iptables -t nat -A POSTROUTING -s 10.8.0.0/24 -d 10.20.0.0/24 -j MASQUERADE

echo "[+] Iniciando OpenVPN"
exec openvpn --config /etc/openvpn/server.conf
