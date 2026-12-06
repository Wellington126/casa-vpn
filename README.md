# Casa-VPN — Monitoramento remoto seguro

Parte **VPN** do projeto *Sistema Inteligente de Segurança Residencial*, da disciplina **Redes Convergentes** (IFPB, curso de Redes de Computadores).

O proprietário acessa o Home Assistant, as câmeras e o histórico de ocorrências de fora da casa **somente por um túnel OpenVPN autenticado e cifrado**. Sem certificado válido, nenhum serviço da casa é alcançável. Toda conexão e tentativa de acesso indevido é registrada em MySQL.

> **Autor:** Wellington Antonio da Silva · 

## Tecnologias da disciplina integradas

| Tecnologia | Papel no projeto |
|---|---|
| **VPN (OpenVPN)** | Túnel cifrado, PKI com certificados e revogação |
| **Containers (Docker Compose)** | Todo o ambiente reproduzível com um comando |
| **MySQL** | Histórico de eventos da VPN (tabela `vpn_events`) |
| **MQTT / Home Assistant** | Estado da VPN publicado no Mosquitto para virar sensor no Home Assistant |

## Arquitetura

```mermaid
flowchart LR
  subgraph internet["Rede 'internet' 10.21.0.0/24"]
    D[dono<br/>certificado válido]
    A[atacante<br/>sem certificado]
    I[invasor<br/>certificado revogado na demo]
  end
  subgraph gw["Gateway"]
    V[vpn-server<br/>OpenVPN + iptables<br/>UDP 1194]
  end
  subgraph casa["Rede 'casa' 10.20.0.0/24 (sem saída para a internet)"]
    HA[Home Assistant :8123]
    DB[(MySQL :3306)]
    MQ[Mosquitto :1883]
    C[collector]
    IP[iperf :5201]
  end
  D -- "túnel 10.8.0.0/24" --> V
  A -. bloqueado .-> V
  I -. recusado .-> V
  V --> HA
  V --> DB
  V --> MQ
  C -- lê logs --> V
  C --> DB
  C --> MQ
```

- A rede `casa` é marcada como `internal`, e só o `vpn-server` liga as duas redes.
- A única porta exposta pelo gateway é **1194/UDP**.
- O servidor entrega ao cliente só a rota da rede da casa (split tunnel).

## Segurança

| Controle | Implementação |
|---|---|
| Autenticação | Certificado por dispositivo (Easy-RSA) + lista de revogação (CRL) |
| Cifra | TLS 1.2+ (negociado TLS 1.3) e canal de dados AES-256-GCM |
| Proteção da porta VPN | `tls-crypt`: pacotes sem a chave são descartados em silêncio |
| Segmentação | Rede da casa isolada da rede "internet" |
| Firewall | `FORWARD` com política DROP; liberadas apenas as portas 8123, 3306, 554, 5201 e ICMP |
| Menor privilégio no banco | `coletor` (INSERT/SELECT) e `dono_ro` (somente SELECT) |
| Segredos | Senhas no `.env`, fora do repositório (`.gitignore`) |

## Estrutura do repositório

```
casa-vpn/
├── docker-compose.yml
├── .env.example            # modelo das senhas (copie para .env)
├── vpn-server/             # Dockerfile, server.conf, entrypoint.sh (PKI + firewall), revoke.sh
├── client/                 # imagem usada por dono, atacante e invasor
├── collector/              # collector.py: logs da VPN -> MySQL + MQTT
├── mysql/                  # criação da tabela e dos usuários
├── mosquitto/              # configuração do broker
├── scripts/                # testes, demo da invasão e coleta de evidências
└── docs/                   # relatório e evidências
```

## Como executar

**Requisitos:** Linux com Docker e Docker Compose v2, e `/dev/net/tun` disponível (`ls /dev/net/tun`).

```bash
git clone https://github.com/wellington126/casa-vpn.git
cd casa-vpn
cp .env.example .env          # edite e troque as senhas
docker compose up -d --build
```

O primeiro start gera a PKI e leva cerca de 1–2 minutos.

**Verificar o túnel:**

```bash
docker compose ps
docker compose exec vpn-server tail -20 /var/log/openvpn/openvpn.log   # "Initialization Sequence Completed"
docker compose exec dono ip -br addr show tun0                        # 10.8.0.x
docker compose exec dono curl -s http://10.20.0.20:8123               # Home Assistant (mock)
```

> O OpenVPN grava em arquivo (`log-append`), por isso o `docker compose logs vpn-server` mostra só a geração da PKI e o firewall.

**Parar e limpar tudo:**

```bash
docker compose --profile ataque down -v
```

## Testes e demonstração

| Script | O que faz |
|---|---|
| `scripts/teste_seguranca.sh` | `nmap` do atacante, acesso direto (bloqueado), acesso pelo túnel, RTT, vazão e consulta ao MySQL |
| `scripts/demo_invasao.sh` | Conecta o `invasor`, revoga o certificado e mostra a tentativa recusada e registrada |
| `scripts/teste_reconexao.sh [seg]` | Derruba o link do gateway por *seg* segundos e mede o tempo até o túnel voltar |
| `scripts/coletar_evidencias.sh` | Gera `evidencias/relatorio_evidencias.txt` com configurações e saídas |

Depois da demo, pare o invasor para não encher o banco de falhas:

```bash
docker compose stop invasor
```

## Resultados (simulação)

| Objetivo | Resultado |
|---|---|
| Nada exposto sem VPN | `nmap` TCP: portas 22, 554, 3306 e 8123 `closed` |
| Porta da VPN não responde sem a chave | `nmap -sU` 1194: `open\|filtered` |
| Segmentação | Atacante não alcança o Home Assistant (`HTTP=000`) |
| Acesso pelo túnel | `HTTP=200` em 1,4 ms |
| Firewall | Porta 22 pelo túnel: bloqueada |
| Latência | 0% de perda; RTT 0,186 / 0,980 / 1,807 ms (mín/méd/máx) |
| Vazão | 1,45 Gbit/s (iperf3, 10 s) |
| Cifra | TLS 1.3 (`TLS_AES_256_GCM_SHA384`), dados em AES-256-GCM |
| Resiliência | Reconexão em 4 s, 2 s e 2 s após queda de 20 s do link |
| Registro | Eventos `conectou`, `status` e `falha_auth` (`certificate revoked`) no MySQL |

## Registro de eventos

Tabela `seguranca.vpn_events`:

| Campo | Conteúdo |
|---|---|
| `data_hora` | Data e horário do evento |
| `dispositivo`, `localizacao` | Dispositivo responsável (`gateway-vpn`) e local |
| `cliente` | Nome do certificado (`dono`, `invasor`) |
| `ip_origem`, `ip_virtual` | IP na internet e IP dentro da VPN |
| `evento` | `conectou`, `desconectou`, `falha_auth`, `status` |
| `bytes_rx`, `bytes_tx` | Bytes da sessão |
| `detalhe` | Motivo (ex.: `certificate revoked`) |

Consultas úteis em `scripts/consultas.sql`. O estado da VPN também é publicado em `casa/vpn/dono_conectado` e `casa/vpn/ultimo_evento` (MQTT).

```bash
source .env
docker compose exec mysql mysql -uroot -p"$MYSQL_ROOT_PASSWORD" seguranca \
  -e "SELECT data_hora,cliente,ip_origem,evento,detalhe FROM vpn_events WHERE evento<>'status' ORDER BY id DESC LIMIT 10;"
```

## Integração com o Home Assistant real

Na simulação, o Home Assistant é um servidor HTTP simples. Para usar o oficial, troque o serviço `homeassistant` por `ghcr.io/home-assistant/home-assistant:stable` (porta 8123, IP `10.20.0.20`) e adicione no `configuration.yaml`:

```yaml
mqtt:
  binary_sensor:
    - name: "Dono conectado na VPN"
      state_topic: "casa/vpn/dono_conectado"
      payload_on: "ON"
      payload_off: "OFF"
```

## Limitações da simulação

- Todos os contêineres rodam no mesmo computador, então latência e vazão **não** representam a internet doméstica nem um Raspberry Pi.
- O link 4G e o nobreak são simulados pela desconexão da rede do contêiner (`docker network disconnect`).
- As chaves dos clientes ficam em um volume compartilhado só por conveniência da simulação. Na implantação real, cada certificado é entregue ao dispositivo por um canal seguro.
- Horários do MySQL estão no fuso local (UTC−3) e os do `openvpn.log` em UTC.

## Do simulado para o hardware real

1. Gateway em Raspberry Pi 5 ou mini PC com Docker, usando este mesmo `docker-compose.yml`.
2. IP fixo no gateway e porta `1194/UDP` aberta no roteador, com DDNS (ou VPS como ponto de encontro, se a operadora usar CGNAT).
3. VLANs no switch, gateway e roteador ligados ao nobreak, e roteador 4G como link de backup.
4. Um certificado por dispositivo do proprietário, gerado com Easy-RSA.

A lista de equipamentos, links e preços está no relatório em `docs/`.

## Solução de problemas

| Sintoma | Causa provável e solução |
|---|---|
| `authentication required - personal access token is expired` ao baixar imagens | Credencial antiga do Docker Hub: rode `docker logout` e tente de novo |
| `dono` fica em "Aguardando certificados" | O `vpn-server` não terminou de gerar a PKI: veja `docker compose logs vpn-server` |
| Sub-rede em conflito ao subir | Troque `10.20.0.0/24` / `10.21.0.0/24` no `docker-compose.yml` e os IPs correspondentes |

## Documentação

- Relatório individual: `docs/Relatorio_VPN_Seguranca_Residencial.docx`
- Evidências: `docs/relatorio_evidencias.txt` e `docs/prints/`
