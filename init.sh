#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$ROOT/common.sh"
source /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 24.04 && $(uname -m) == x86_64 ]] || { echo 'Se requiere Ubuntu Server 24.04 amd64.' >&2; exit 1; }
[[ -n $OLLAMA_VERSION ]] || { echo 'Completar OLLAMA_VERSION en versions.env con la versión original.' >&2; exit 1; }
for f in alertmanager/receiver.py proxy/requirements.txt proxy/app/main.py locust/requirements.txt locust/locustfile.py locust/run_experiments.sh metrics/requirements.txt metrics/main.py; do
    [[ -f "$ROOT/$f" ]] || { echo "Falta archivo original: $f" >&2; exit 1; }
done
sudo apt-get update
sudo apt-get install -y curl ca-certificates jq python3 python3-venv tar gzip zstd gpg util-linux
[[ $(python3 -c 'import platform; print(platform.python_version())') == "$PYTHON_VERSION" ]] || { echo "Python distinto del original: se requiere $PYTHON_VERSION" >&2; exit 1; }
if [[ -n $(swapon --noheadings) ]]; then echo 'La VM experimental no tenía swap. Revisar manualmente antes de continuar.' >&2; exit 1; fi
for component in ollama proxy node_exporter alertmanager prometheus grafana locust metrics; do
    printf '\n=== %s ===\n' "$component"
    bash "$ROOT/$component/script.sh"
done
for attempt in {1..12}; do
if curl -fsS http://127.0.0.1:9090/api/v1/targets | jq -e '[.data.activeTargets[] | select(.health=="up") | .labels.job] | contains(["prometheus","node_exporter","ollama_proxy"])' >/dev/null; then break; fi
[[ $attempt != 12 ]] || { echo "Revisar targets de Prometheus" >&2; exit 1; }
sleep 5
done
echo 'Entorno instalado. Las pruebas de carga se ejecutan manualmente.'
