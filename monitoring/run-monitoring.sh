#!/bin/bash
# Runs Prometheus, Alertmanager, the Blackbox exporter and Grafana as Docker
# containers on the master machine, on a shared Docker network.
set -euo pipefail
cd "$(dirname "$0")"

docker network create monitoring 2>/dev/null || true
docker volume create prometheus-data >/dev/null
docker volume create grafana-data >/dev/null

# Host network: probes from the Docker bridge to a K3s NodePort lose their
# first SYN (Docker and K3s iptables rules clash), adding a 1 s retransmit.
docker run -d --name blackbox --restart unless-stopped \
  --network host \
  prom/blackbox-exporter:latest

docker run -d --name alertmanager --restart unless-stopped \
  --network monitoring -p 9093:9093 \
  -v /opt/monitoring/alertmanager.yml:/etc/alertmanager/alertmanager.yml:ro \
  -v /opt/monitoring/gmail_app_password:/etc/alertmanager/gmail_app_password:ro \
  prom/alertmanager:latest \
  --config.file=/etc/alertmanager/alertmanager.yml

docker run -d --name prometheus --restart unless-stopped \
  --network monitoring -p 9090:9090 \
  -v /opt/monitoring/prometheus.yml:/etc/prometheus/prometheus.yml:ro \
  -v /opt/monitoring/alerts.yml:/etc/prometheus/alerts.yml:ro \
  -v prometheus-data:/prometheus \
  prom/prometheus:latest \
  --config.file=/etc/prometheus/prometheus.yml \
  --storage.tsdb.path=/prometheus \
  --web.enable-lifecycle

docker run -d --name grafana --restart unless-stopped \
  --network monitoring -p 3000:3000 \
  -v grafana-data:/var/lib/grafana \
  -v /opt/monitoring/grafana/provisioning:/etc/grafana/provisioning:ro \
  -e GF_SECURITY_ADMIN_USER=admin \
  -e GF_SECURITY_ADMIN_PASSWORD__FILE=/etc/grafana/provisioning/admin_password \
  -e GF_USERS_ALLOW_SIGN_UP=false \
  grafana/grafana:latest
