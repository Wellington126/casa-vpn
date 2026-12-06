#!/usr/bin/env bash
# Testes de segurança e desempenho da VPN (rodar na pasta do projeto)
x() { docker compose exec -T "$@"; }
echo "=== [1] ATACANTE sem VPN: portas visíveis no gateway ==="
x atacante nmap -Pn -p 22,554,3306,8123 10.21.0.10
echo "=== [1b] ATACANTE: UDP/1194 (tls-crypt => sem resposta a pacotes não autenticados) ==="
x atacante nmap -Pn -sU -p 1194 10.21.0.10
echo "=== [2] ATACANTE tenta alcançar o Home Assistant direto (deve falhar) ==="
x atacante curl -s -m 4 -o /dev/null -w "HTTP=%{http_code}\n" http://10.20.0.20:8123 || echo "FALHOU (esperado: sem rota para a rede da casa)"
echo "=== [3] DONO via VPN ==="
x dono ip -br addr show tun0
x dono curl -s -m 5 -o /dev/null -w "HA via VPN: HTTP=%{http_code} tempo=%{time_total}s\n" http://10.20.0.20:8123
echo "=== [3b] Porta NÃO liberada no firewall (22) deve falhar ==="
x dono bash -c 'timeout 3 bash -c "</dev/tcp/10.20.0.20/22" && echo ABERTA || echo "bloqueada (esperado)"'
echo "=== [4] RTT dentro do túnel (20 pacotes) ==="
x dono ping -c 20 -i 0.2 10.20.0.20 | tail -3
echo "=== [5] Vazão (iperf3, 10 s) ==="
x dono iperf3 -c 10.20.0.40 -t 10 | tail -4
echo "=== [6] Consulta ao MySQL pelo dono (usuário somente leitura) ==="
source .env
x dono mysql -h 10.20.0.30 -udono_ro -p"$RO_PASS" seguranca -e "SELECT data_hora,cliente,evento,bytes_rx,bytes_tx FROM vpn_events ORDER BY id DESC LIMIT 5;"
