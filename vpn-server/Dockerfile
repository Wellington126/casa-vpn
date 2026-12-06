FROM debian:bookworm-slim
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      openvpn easy-rsa iptables iproute2 tcpdump procps ca-certificates \
    && rm -rf /var/lib/apt/lists/*
COPY server.conf /etc/openvpn/server.conf
COPY entrypoint.sh revoke.sh /usr/local/bin/
RUN chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/revoke.sh
EXPOSE 1194/udp
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
