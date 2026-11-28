#!/usr/bin/env bash
set -euo pipefail

# Ejecutar con sudo. AM_VERSION permite fijar una release para reproducibilidad.
setup_alertmanager() (
    set -euo pipefail
    [[ $EUID -eq 0 ]] || { echo 'Ejecutar con sudo' >&2; exit 1; }
    for cmd in curl jq tar sha256sum python3 promtool runuser systemctl; do
        command -v "$cmd" >/dev/null || { echo "Falta $cmd" >&2; exit 1; }
    done
    [[ $(uname -m) == x86_64 ]] || { echo 'Se requiere amd64' >&2; exit 1; }
    systemctl is-active --quiet prometheus.service
    # No sobrescribir la configuración principal de Prometheus.
    local tmp
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    curl -fsS http://127.0.0.1:9090/api/v1/status/config | jq -er '.data.yaml' > "$tmp/prometheus-loaded.yml"
    grep -Fq '/etc/prometheus/rules/*.yml' "$tmp/prometheus-loaded.yml" || { echo 'Falta rule_files esperado en Prometheus' >&2; exit 1; }
    grep -Fq '127.0.0.1:9093' "$tmp/prometheus-loaded.yml" || { echo 'Falta el target de Alertmanager en Prometheus' >&2; exit 1; }
    local version=${AM_VERSION:-}
    if [[ -z $version ]] && command -v alertmanager >/dev/null; then
        version=$(alertmanager --version 2>&1 | sed -n '1s/.*version \([^ ]*\).*/\1/p')
    fi
    if [[ -z $version ]]; then
        version=$(curl -fsSL https://api.github.com/repos/prometheus/alertmanager/releases/latest | jq -er '.tag_name | ltrimstr("v")')
    fi
    version=${version#v}
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Version invalida' >&2; exit 1; }
    local archive="alertmanager-${version}.linux-amd64.tar.gz"
    local base="https://github.com/prometheus/alertmanager/releases/download/v${version}"
    curl -fsSL "$base/$archive" -o "$tmp/$archive"
    curl -fsSL "$base/sha256sums.txt" -o "$tmp/sha256sums.txt"
    (cd "$tmp"; awk -v f="$archive" '$2==f || $2=="*"f {print}' sha256sums.txt | sha256sum --check --strict)
    tar -xzf "$tmp/$archive" -C "$tmp"
    install -m 0755 "$tmp/alertmanager-${version}.linux-amd64/alertmanager" /usr/local/bin/alertmanager
    install -m 0755 "$tmp/alertmanager-${version}.linux-amd64/amtool" /usr/local/bin/amtool
    getent passwd alertmanager >/dev/null || useradd --system --no-create-home --shell /usr/sbin/nologin --user-group alertmanager
    install -d -o root -g alertmanager -m 0750 /etc/alertmanager
    install -d -o alertmanager -g alertmanager -m 0750 /var/lib/alertmanager
    install -d -o root -g prometheus -m 0750 /etc/prometheus/rules
    install -d -o root -g root -m 0755 /usr/local/lib/alertmanager-webhook

    cat > "$tmp/alertmanager.yml" <<'YAML'
route:
  receiver: local-webhook
  group_by: [alertname, experiment_id]
  group_wait: 10s
  group_interval: 30s
  repeat_interval: 5m
receivers:
  - name: local-webhook
    webhook_configs:
      - url: http://127.0.0.1:9095/alerts
        send_resolved: true
YAML
    cat > "$tmp/ollama_alerts.yml" <<'YAML'
groups:
  - name: ollama_alerts
    rules:
      - alert: OllamaTTFTSLOViolation
        expr: |
          histogram_quantile(0.95,
            sum by (le, experiment_id) (
              rate(ollama_ttft_seconds_bucket{experiment_id=~"E(0[1-9]|1[0-8])"}[1m])
            )
          ) >= 2
        for: 30s
        labels:
          severity: critical
        annotations:
          summary: "TTFT p95 estimado alcanza el umbral del SLO"
          description: "Experimento {{ $labels.experiment_id }}: {{ $value }} segundos."
      - alert: OllamaServiceUnavailable
        expr: ollama_service_available == 0
        for: 15s
        labels:
          severity: critical
        annotations:
          summary: "Comprobacion de disponibilidad de Ollama fallida"
      - alert: HighCPUUsage
        expr: 100 * (1 - avg(rate(node_cpu_seconds_total{mode="idle"}[1m]))) > 90
        for: 1m
        labels:
          severity: warning
        annotations:
          summary: "CPU no inactiva superior al 90%"
      - alert: LowAvailableMemory
        expr: 100 * node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes < 15
        for: 1m
        labels:
          severity: warning
        annotations:
          summary: "RAM disponible inferior al 15%"
      - alert: OllamaProxyUnavailable
        expr: up{job="ollama_proxy"} == 0
        for: 15s
        labels:
          severity: critical
        annotations:
          summary: "Prometheus no puede recolectar las metricas del proxy"
YAML
    cat > "$tmp/receiver.py" <<'PY'
import json
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer

class Receiver(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200 if self.path == '/health' else 404)
        self.end_headers()

    def do_POST(self):
        if self.path != '/alerts':
            self.send_error(404)
            return
        try:
            self.connection.settimeout(10)
            size = int(self.headers.get('Content-Length', '0'))
            if not 0 < size <= 1024 * 1024:
                self.send_error(413)
                return
            payload = json.loads(self.rfile.read(size))
            if not isinstance(payload, dict) or not isinstance(payload.get('alerts'), list):
                self.send_error(400)
                return
        except (ValueError, OSError):
            self.send_error(400)
            return
        print(json.dumps({'received_at': datetime.now(timezone.utc).isoformat(),
                          'notification': payload}, ensure_ascii=False), flush=True)
        self.send_response(200)
        self.end_headers()

HTTPServer(('127.0.0.1', 9095), Receiver).serve_forever()
PY
    cat > "$tmp/alertmanager.service" <<'UNIT'
[Unit]
Description=Prometheus Alertmanager
After=network.target alertmanager-webhook.service
Wants=alertmanager-webhook.service
[Service]
Type=simple
User=alertmanager
Group=alertmanager
ExecStart=/usr/local/bin/alertmanager --config.file=/etc/alertmanager/alertmanager.yml --storage.path=/var/lib/alertmanager --web.listen-address=127.0.0.1:9093 --cluster.listen-address=
Restart=always
RestartSec=3
NoNewPrivileges=true
PrivateTmp=true
UMask=0027
[Install]
WantedBy=multi-user.target
UNIT
    cat > "$tmp/alertmanager-webhook.service" <<'UNIT'
[Unit]
Description=Local Alertmanager notification receiver
After=network.target
[Service]
Type=simple
DynamicUser=true
ExecStart=/usr/bin/python3 -u /usr/local/lib/alertmanager-webhook/receiver.py
Restart=always
RestartSec=3
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
StandardOutput=journal
StandardError=journal
[Install]
WantedBy=multi-user.target
UNIT
    amtool check-config "$tmp/alertmanager.yml"
    promtool check rules "$tmp/ollama_alerts.yml"
    # Copias de seguridad fuera del glob de reglas.
    local backup="$tmp/backup"
    mkdir "$backup"
    for f in /etc/alertmanager/alertmanager.yml /etc/prometheus/rules/ollama_alerts.yml /etc/systemd/system/alertmanager.service /etc/systemd/system/alertmanager-webhook.service /usr/local/lib/alertmanager-webhook/receiver.py; do
        if [[ -e $f ]]; then cp -a --parents "$f" "$backup"; fi
    done
    if [[ -n $(find "$backup" -type f -print -quit) ]]; then
        local dest
        dest=$(mktemp -d /var/backups/alertmanager-XXXXXXXX)
        cp -a "$backup/." "$dest/"
        echo "Backup: $dest"
    fi
    install -o root -g alertmanager -m 0640 "$tmp/alertmanager.yml" /etc/alertmanager/alertmanager.yml
    install -o root -g prometheus -m 0640 "$tmp/ollama_alerts.yml" /etc/prometheus/rules/ollama_alerts.yml
    install -m 0644 "$tmp/receiver.py" /usr/local/lib/alertmanager-webhook/receiver.py
    install -m 0644 "$tmp/alertmanager.service" /etc/systemd/system/alertmanager.service
    install -m 0644 "$tmp/alertmanager-webhook.service" /etc/systemd/system/alertmanager-webhook.service
    runuser -u alertmanager -- amtool check-config /etc/alertmanager/alertmanager.yml
    runuser -u prometheus -- promtool check config /etc/prometheus/prometheus.yml
    systemctl daemon-reload
    systemctl enable alertmanager-webhook.service alertmanager.service
    systemctl restart alertmanager-webhook.service
    systemctl restart alertmanager.service
    for url in http://127.0.0.1:9095/health http://127.0.0.1:9093/-/ready; do
        curl -fsS --retry 15 --retry-delay 1 --retry-connrefused "$url" >/dev/null
    done
    systemctl kill --kill-whom=main --signal=HUP prometheus.service
    local loaded=0
    for ((i=0;i<30;i++)); do
        if curl -fsS http://127.0.0.1:9090/api/v1/rules | jq -e '[.data.groups[] | select(.name=="ollama_alerts") | .rules[].name] | length == 5' >/dev/null; then loaded=1; break; fi
        sleep 1
    done
    [[ $loaded == 1 ]] || { echo 'No se confirmo la carga de las reglas' >&2; exit 1; }
    alertmanager --version
    curl -fsS http://127.0.0.1:9090/api/v1/rules | jq '.data.groups[] | select(.name=="ollama_alerts") | .rules[] | {name,state,health,lastError}'
    curl -fsS http://127.0.0.1:9090/api/v1/alertmanagers | jq '.data'
)

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    setup_alertmanager "$@"
fi
