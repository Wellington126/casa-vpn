#!/usr/bin/env bash
cd "$(dirname "$0")/.."
source .env
mkdir -p evidencias
OUT=evidencias/relatorio_evidencias.txt
: > "$OUT"
sec() { printf '\n\n==================== %s ====================\n' "$1" | tee -a "$OUT"; }
run() { echo "\$ $*" | tee -a "$OUT"; "$@" 2>&1 | tee -a "$OUT"; }

sec "AMBIENTE"
run date
run docker --version
run docker compose version

sec "CONTAINERS EM EXECUÇÃO"
run docker compose ps

sec "CONFIG: docker-compose.yml"
tee -a "$OUT" < docker-compose.yml
sec "CONFIG: vpn-server/server.conf"
tee -a "$OUT" < vpn-server/server.conf
sec "CONFIG: client/client.conf"
tee -a "$OUT" < client/client.conf
sec "CONFIG: vpn-server/entrypoint.sh (PKI + firewall)"
tee -a "$OUT" < vpn-server/entrypoint.sh

sec "FIREWALL NO GATEWAY (iptables)"
run docker compose exec -T vpn-server iptables -S FORWARD
run docker compose exec -T vpn-server iptables -t nat -S POSTROUTING

sec "LOG DO SERVIDOR OPENVPN"
run docker compose exec -T vpn-server tail -25 /var/log/openvpn/openvpn.log
sec "CLIENTES CONECTADOS (status.log)"
run docker compose exec -T vpn-server cat /var/log/openvpn/status.log

sec "TÚNEL DO DONO"
run docker compose exec -T dono ip -br addr show tun0
run docker compose exec -T dono ip route

sec "ACESSO AO HOME ASSISTANT VIA VPN"
run docker compose exec -T dono curl -s -m 5 http://10.20.0.20:8123
run docker compose exec -T dono ping -c 5 10.20.0.20

sec "ATACANTE SEM VPN"
run docker compose exec -T atacante nmap -Pn -p 22,554,3306,8123 10.21.0.10
echo '$ curl http://10.20.0.20:8123 (do atacante)' | tee -a "$OUT"
docker compose exec -T atacante curl -s -m 4 http://10.20.0.20:8123 2>&1 | tee -a "$OUT"
echo "(sem resposta = acesso bloqueado, como esperado)" | tee -a "$OUT"

sec "EVENTOS REGISTRADOS NO MYSQL (vpn_events)"
echo '$ mysql seguranca -e "SELECT ... FROM vpn_events ORDER BY id DESC LIMIT 15"' | tee -a "$OUT"
docker compose exec -T mysql mysql -uroot -p"$MYSQL_ROOT_PASSWORD" seguranca \
  -e "SELECT data_hora,cliente,ip_origem,evento,bytes_rx,bytes_tx,detalhe FROM vpn_events ORDER BY id DESC LIMIT 15;" 2>/dev/null | tee -a "$OUT"

sec "MQTT (integração com Home Assistant)"
run docker compose exec -T mosquitto mosquitto_sub -t 'casa/#' -v -C 2 -W 5

echo; echo "Relatório salvo em: $OUT"
