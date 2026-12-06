"""Lê status.log / openvpn.log do OpenVPN, grava eventos no MySQL e publica no MQTT."""
import os, re, time, json
from datetime import datetime
import mysql.connector
import paho.mqtt.client as mqtt

STATUS = "/logs/status.log"
LOG = "/logs/openvpn.log"
POLL = 5            # segundos entre leituras
STATUS_EVERY = 60   # segundos entre linhas 'status' (para medir MB/dia)

DB = dict(host=os.environ["DB_HOST"], user=os.environ["DB_USER"],
          password=os.environ["DB_PASS"], database=os.environ["DB_NAME"])

RE_VERIFY = re.compile(
    r"(\d+\.\d+\.\d+\.\d+):\d+ VERIFY ERROR: depth=\d+, error=(.+?): .*?CN=([^,\s/]+)")

cliente_mqtt = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)


def mqtt_pub(topico, msg, retain=True):
    try:
        cliente_mqtt.publish(topico, msg, retain=retain)
    except Exception as e:
        print("[mqtt] erro:", e)


def grava(evento, cliente=None, ip_origem=None, ip_virtual=None, rx=0, tx=0, detalhe=None):
    sql = ("INSERT INTO vpn_events (data_hora, cliente, ip_origem, ip_virtual, evento,"
           " bytes_rx, bytes_tx, detalhe) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)")
    cn = mysql.connector.connect(**DB)
    try:
        cur = cn.cursor()
        cur.execute(sql, (datetime.now(), cliente, ip_origem, ip_virtual, evento, rx, tx, detalhe))
        cn.commit()
    finally:
        cn.close()
    print(f"[evento] {evento} cliente={cliente} origem={ip_origem} {detalhe or ''}")
    if evento != "status":
        mqtt_pub("casa/vpn/ultimo_evento", json.dumps(
            {"evento": evento, "cliente": cliente, "origem": ip_origem, "detalhe": detalhe,
             "hora": datetime.now().isoformat(timespec="seconds")}))


def le_status():
    """Retorna {cn: {real, virtual, rx, tx}} a partir do status v2 (CSV)."""
    out = {}
    try:
        with open(STATUS) as f:
            for linha in f:
                p = linha.strip().split(",")
                if p[0] == "CLIENT_LIST" and len(p) >= 7:
                    out[p[1]] = dict(real=p[2].split(":")[0], virtual=p[3],
                                     rx=int(p[5]), tx=int(p[6]))
    except FileNotFoundError:
        pass
    return out


def espera_mysql():
    while True:
        try:
            mysql.connector.connect(**DB).close()
            return
        except Exception as e:
            print("[db] aguardando MySQL...", e)
            time.sleep(3)


def main():
    espera_mysql()
    try:
        cliente_mqtt.connect_async(os.environ.get("MQTT_HOST", "mosquitto"), 1883)
        cliente_mqtt.loop_start()
    except Exception as e:
        print("[mqtt] indisponível:", e)

    anteriores = {}
    ultimo_status = 0.0
    pos = os.path.getsize(LOG) if os.path.exists(LOG) else 0
    mqtt_pub("casa/vpn/dono_conectado", "OFF")
    print("[+] Coletor ativo")

    while True:
        # 1) conexões / desconexões
        atuais = le_status()
        for cn, d in atuais.items():
            if cn not in anteriores:
                grava("conectou", cn, d["real"], d["virtual"], d["rx"], d["tx"])
                if cn == "dono":
                    mqtt_pub("casa/vpn/dono_conectado", "ON")
        for cn, d in anteriores.items():
            if cn not in atuais:
                grava("desconectou", cn, d["real"], d["virtual"], d["rx"], d["tx"])
                if cn == "dono":
                    mqtt_pub("casa/vpn/dono_conectado", "OFF")
        # 2) amostra periódica de bytes (para MB/dia)
        if time.time() - ultimo_status >= STATUS_EVERY:
            for cn, d in atuais.items():
                grava("status", cn, d["real"], d["virtual"], d["rx"], d["tx"])
            ultimo_status = time.time()
        anteriores = atuais

        # 3) falhas de autenticação no log
        try:
            tam = os.path.getsize(LOG)
            if tam < pos:
                pos = 0
            with open(LOG, errors="ignore") as f:
                f.seek(pos)
                for linha in f:
                    m = RE_VERIFY.search(linha)
                    if m:
                        ip, erro, cn = m.groups()
                        grava("falha_auth", cn, ip, None, detalhe=erro)
                pos = f.tell()
        except FileNotFoundError:
            pass
        time.sleep(POLL)


if __name__ == "__main__":
    main()
