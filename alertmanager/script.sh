#!/usr/bin/env bash
set -euo pipefail
DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$DIR/../common.sh"
account alertmanager
release_install prometheus/alertmanager alertmanager "$ALERTMANAGER_VERSION" alertmanager amtool
sudo install -d -m 750 -o root -g alertmanager /etc/alertmanager /usr/local/lib/alertmanager-webhook
sudo install -d -m 750 -o alertmanager -g alertmanager /var/lib/alertmanager
backup_file /etc/alertmanager/alertmanager.yml
backup_file /usr/local/lib/alertmanager-webhook/receiver.py
sudo install -m 640 -o root -g alertmanager "$DIR/alertmanager.yml" /etc/alertmanager/alertmanager.yml
receiver="$DIR/receiver.py"
[[ -f "$receiver" ]] || { echo "Falta receiver.py." >&2; exit 1; }
sudo install -m 640 -o root -g alertmanager "$receiver" /usr/local/lib/alertmanager-webhook/receiver.py
sudo -u alertmanager /usr/local/bin/amtool check-config /etc/alertmanager/alertmanager.yml
unit "$DIR/alertmanager-webhook.service"
unit "$DIR/alertmanager.service"
wait_http http://127.0.0.1:9095/health
wait_http http://127.0.0.1:9093/-/ready
