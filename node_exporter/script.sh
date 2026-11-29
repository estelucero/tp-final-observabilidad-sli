#!/usr/bin/env bash
set -euo pipefail
DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$DIR/../common.sh"
account node_exporter
release_install prometheus/node_exporter node_exporter "$NODE_EXPORTER_VERSION" node_exporter
unit "$DIR/node_exporter.service"
wait_http http://127.0.0.1:9100/metrics
