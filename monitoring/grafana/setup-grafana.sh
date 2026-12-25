#!/bin/bash
# Creates the dashboard and the Viewer user through the Grafana HTTP API.
# Usage: setup-grafana.sh <viewer-username> <viewer-password>
set -euo pipefail
cd "$(dirname "$0")"
ADMIN_PASS=$(cat /opt/monitoring/grafana/provisioning/admin_password)
G="http://localhost:3000"
until curl -fs "$G/api/health" >/dev/null; do sleep 2; done
curl -fs -u "admin:$ADMIN_PASS" -H 'Content-Type: application/json' \
  -X POST "$G/api/dashboards/db" --data @dashboard.json; echo
curl -s -u "admin:$ADMIN_PASS" -H 'Content-Type: application/json' \
  -X POST "$G/api/admin/users" \
  --data "{\"name\":\"Evaluator\",\"login\":\"$1\",\"password\":\"$2\",\"OrgId\":1}"; echo
