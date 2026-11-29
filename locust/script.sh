#!/usr/bin/env bash
set -euo pipefail
DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$DIR/../common.sh"
venv_install "$DIR" "locust==$LOCUST_VERSION"
mkdir -p "$DIR/results"
chmod +x "$DIR/run_experiments.sh"
grep -Eq '^DURATION=5m([[:space:]]|$)' "$DIR/run_experiments.sh" || { echo "Revisar DURATION=5m del script experimental original." >&2; exit 1; }
"$DIR/.venv/bin/locust" --version
