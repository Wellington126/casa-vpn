#!/usr/bin/env bash
# Simula queda do link de internet do gateway e mede o tempo até o dono voltar a acessar a casa.
QUEDA=${1:-20}   # segundos de queda
echo "[+] Derrubando link da internet do gateway por ${QUEDA}s..."
docker network disconnect casa_internet vpn-server
sleep "$QUEDA"
docker network connect --ip 10.21.0.10 casa_internet vpn-server
T0=$(date +%s)
echo "[+] Link restaurado. Aguardando o túnel voltar..."
until docker compose exec -T dono ping -c1 -W1 10.20.0.20 >/dev/null 2>&1; do sleep 1; done
T1=$(date +%s)
echo "Tempo de reconexão após o retorno do link: $((T1 - T0)) s"
