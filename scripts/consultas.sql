-- MB trafegados por dia por cliente (maior contador visto no dia)
SELECT DATE(data_hora) AS dia, cliente,
       ROUND((MAX(bytes_rx)+MAX(bytes_tx))/1024/1024,2) AS mb_dia
FROM vpn_events WHERE evento IN ('status','desconectou')
GROUP BY dia, cliente;

-- Falhas de autenticação por origem
SELECT ip_origem, cliente, COUNT(*) AS tentativas, MAX(data_hora) AS ultima
FROM vpn_events WHERE evento='falha_auth' GROUP BY ip_origem, cliente;
