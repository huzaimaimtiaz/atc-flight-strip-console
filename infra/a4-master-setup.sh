#!/bin/bash
# Assignment 4: sets up the K3s master (m7i-flex.large) with Docker, Jenkins,
# Node Exporter and the monitoring containers. Run with sudo from the repo root.
set -euxo pipefail
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd)
PUBLIC_IP="${1:?usage: a4-master-setup.sh <elastic-ip>}"

# K3s API certificate must also be valid for the Elastic IP.
mkdir -p /etc/rancher/k3s
grep -q "$PUBLIC_IP" /etc/rancher/k3s/config.yaml 2>/dev/null || {
  printf 'write-kubeconfig-mode: "0644"\ntls-san:\n  - %s\n' "$PUBLIC_IP" > /etc/rancher/k3s/config.yaml
  systemctl restart k3s
}

# Docker (for the monitoring containers and Jenkins builds).
export DEBIAN_FRONTEND=noninteractive
command -v docker || { apt-get update; apt-get install -y docker.io; }
systemctl enable --now docker
usermod -aG docker ubuntu

# Node Exporter on port 9100.
bash "$REPO_DIR/infra/install-node-exporter.sh"

# Monitoring configuration in /opt/monitoring.
mkdir -p /opt/monitoring/grafana/provisioning
cp "$REPO_DIR"/monitoring/{prometheus.yml,alerts.yml,alertmanager.yml} /opt/monitoring/
cp -r "$REPO_DIR"/monitoring/grafana/provisioning/datasources /opt/monitoring/grafana/provisioning/
[ -s /opt/monitoring/grafana/provisioning/admin_password ] || \
  openssl rand -base64 18 | tr -d '/+=' > /opt/monitoring/grafana/provisioning/admin_password
chmod 644 /opt/monitoring/grafana/provisioning/admin_password
