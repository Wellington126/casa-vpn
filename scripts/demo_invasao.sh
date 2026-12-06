#!/usr/bin/env bash
# Roteiro da demonstração de "tentativa de invasão"
set -e
ROOT=$(grep MYSQL_ROOT .env | cut -d= -f2)
q() { docker compose exec -T mysql mysql -uroot -p"$ROOT" seguranca -e "$1" 2>/dev/null; }
echo "[1] Invasor com certificado AINDA válido conecta (celular roubado)"
docker compose --profile ataque up -d invasor
sleep 20
q "SELECT data_hora,cliente,evento FROM vpn_events ORDER BY id DESC LIMIT 3;"
echo "[2] Dono percebe o roubo: revogando certificado do 'invasor'"
docker compose exec -T vpn-server revoke.sh invasor
docker compose restart invasor
sleep 20
echo "[3] Tentativas com certificado revogado registradas:"
q "SELECT data_hora,cliente,ip_origem,evento,detalhe FROM vpn_events WHERE evento='falha_auth' ORDER BY id DESC LIMIT 3;"
