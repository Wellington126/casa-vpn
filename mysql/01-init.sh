#!/bin/bash
set -e
mysql -uroot -p"$MYSQL_ROOT_PASSWORD" <<SQL
CREATE DATABASE IF NOT EXISTS seguranca CHARACTER SET utf8mb4;
USE seguranca;
CREATE TABLE IF NOT EXISTS vpn_events (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  data_hora   DATETIME      NOT NULL,
  dispositivo VARCHAR(64)   NOT NULL DEFAULT 'gateway-vpn',
  localizacao VARCHAR(64)   NOT NULL DEFAULT 'rack da casa',
  cliente     VARCHAR(64),
  ip_origem   VARCHAR(45),
  ip_virtual  VARCHAR(45),
  evento      ENUM('conectou','desconectou','falha_auth','status') NOT NULL,
  bytes_rx    BIGINT DEFAULT 0,
  bytes_tx    BIGINT DEFAULT 0,
  detalhe     VARCHAR(255),
  INDEX idx_data (data_hora),
  INDEX idx_cliente (cliente)
);
CREATE USER IF NOT EXISTS 'coletor'@'%' IDENTIFIED BY '${COLETOR_PASS}';
GRANT INSERT, SELECT ON seguranca.vpn_events TO 'coletor'@'%';
CREATE USER IF NOT EXISTS 'dono_ro'@'%' IDENTIFIED BY '${RO_PASS}';
GRANT SELECT ON seguranca.* TO 'dono_ro'@'%';
FLUSH PRIVILEGES;
SQL
