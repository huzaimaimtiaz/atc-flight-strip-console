#!/bin/bash
# Installs Prometheus Node Exporter as a systemd service on port 9100.
set -euxo pipefail
VER=1.9.1
id node_exporter 2>/dev/null || useradd --system --no-create-home --shell /usr/sbin/nologin node_exporter
if [ ! -x /usr/local/bin/node_exporter ]; then
  cd /tmp
  curl -fsSLO "https://github.com/prometheus/node_exporter/releases/download/v${VER}/node_exporter-${VER}.linux-amd64.tar.gz"
  tar xzf "node_exporter-${VER}.linux-amd64.tar.gz"
  install -m 755 "node_exporter-${VER}.linux-amd64/node_exporter" /usr/local/bin/node_exporter
fi
cat > /etc/systemd/system/node_exporter.service <<'UNIT'
[Unit]
Description=Prometheus Node Exporter
After=network-online.target

[Service]
User=node_exporter
ExecStart=/usr/local/bin/node_exporter --web.listen-address=:9100
Restart=always

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now node_exporter
