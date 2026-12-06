# Casa-VPN — Monitoramento remoto seguro (OpenVPN + Docker + MySQL + MQTT)

## Pré-requisitos (Linux Mint)
    docker --version && docker compose version
    ls /dev/net/tun            # precisa existir

## Subir
    docker compose up -d --build
    docker compose logs -f collector
    docker compose exec vpn-server tail -f /var/log/openvpn/openvpn.log   # log do OpenVPN (Ctrl+C sai)

## Verificar
    docker compose exec dono ip -br addr show tun0      # 10.8.0.x
    docker compose exec dono curl -s http://10.20.0.20:8123

## Testes (viram as medições do relatório)
    ./scripts/teste_seguranca.sh        # nmap, RTT, vazão, MySQL read-only
    ./scripts/teste_reconexao.sh 20     # queda de 20 s do link + tempo de reconexão
    ./scripts/demo_invasao.sh           # certificado revogado => falha_auth no MySQL

## Evidência no Wireshark
    docker compose exec vpn-server tcpdump -i any -w /var/log/openvpn/captura.pcap udp port 1194
    # em outro terminal, gere tráfego (curl/ping no dono); depois Ctrl+C e:
    docker compose cp vpn-server:/var/log/openvpn/captura.pcap .
    wireshark captura.pcap     # só pacotes OpenVPN; payload ilegível

## Consultar eventos
    source .env
    docker compose exec mysql mysql -uroot -p"$MYSQL_ROOT_PASSWORD" seguranca \
       -e "SELECT * FROM vpn_events ORDER BY id DESC LIMIT 20;"
    docker compose exec mosquitto mosquitto_sub -t 'casa/#' -v

## Home Assistant de verdade
Troque o serviço `homeassistant` por `ghcr.io/home-assistant/home-assistant:stable`
(porta 8123, IP 10.20.0.20) e, no configuration.yaml, use o MQTT:

    mqtt:
      binary_sensor:
        - name: "Dono conectado na VPN"
          state_topic: "casa/vpn/dono_conectado"
          payload_on: "ON"
          payload_off: "OFF"

## Parar / limpar
    docker compose --profile ataque down -v
