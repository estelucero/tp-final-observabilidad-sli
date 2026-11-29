#!/usr/bin/env bash
set -euo pipefail
DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$DIR/../common.sh"
venv_install "$DIR" "fastapi==$FASTAPI_VERSION" "uvicorn==$UVICORN_VERSION" "httpx==$HTTPX_VERSION" "prometheus-client==$PROMETHEUS_CLIENT_VERSION"
mkdir -p "$DIR/data"
(umask 027; touch "$DIR/data/measurements.jsonl")
unit "$DIR/ollama-proxy.service"
wait_http http://127.0.0.1:8000/metrics
