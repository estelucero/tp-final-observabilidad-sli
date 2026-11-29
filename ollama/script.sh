#!/usr/bin/env bash
set -euo pipefail
DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$DIR/../common.sh"
[[ -n $OLLAMA_VERSION ]] || { echo 'Completar OLLAMA_VERSION'; exit 1; }
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
curl -fsSL https://ollama.com/install.sh -o "$tmp"
OLLAMA_VERSION="$OLLAMA_VERSION" sh "$tmp"
sudo install -d -m 755 /etc/systemd/system/ollama.service.d
backup_file /etc/systemd/system/ollama.service.d/override.conf
sudo install -m 644 "$DIR/override.conf" /etc/systemd/system/ollama.service.d/override.conf
sudo systemctl daemon-reload
sudo systemctl enable --now ollama.service
sudo systemctl restart ollama.service
wait_http http://127.0.0.1:11434/api/tags
curl -fsS http://127.0.0.1:11434/api/version | jq -e --arg v "$OLLAMA_VERSION" '.version==$v' >/dev/null
ollama pull "$MODEL"
ollama show "$MODEL" | grep -q Q4_K_M
ollama list | awk -v model="$MODEL" -v id="$MODEL_ID_PREFIX" '$1==model && index($2,id)==1 {ok=1} END{exit !ok}' || { echo 'El identificador del modelo no coincide con el original. Revisar antes de experimentar.' >&2; exit 1; }
