#!/usr/bin/env bash
set -euo pipefail
DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$DIR/../common.sh"
account prometheus
release_install prometheus/prometheus prometheus "$PROMETHEUS_VERSION" prometheus promtool
sudo install -d -m 750 -o root -g prometheus /etc/prometheus /etc/prometheus/rules
sudo install -d -m 750 -o prometheus -g prometheus /var/lib/prometheus
backup_file /etc/prometheus/prometheus.yml
backup_file /etc/prometheus/rules/ollama_alerts.yml
sudo install -m 640 -o root -g prometheus "$DIR/prometheus.yml" /etc/prometheus/prometheus.yml
sudo install -m 640 -o root -g prometheus "$DIR/rules/ollama_alerts.yml" /etc/prometheus/rules/ollama_alerts.yml
sudo -u prometheus /usr/local/bin/promtool check config /etc/prometheus/prometheus.yml
unit "$DIR/prometheus.service"
wait_http http://127.0.0.1:9090/-/ready
