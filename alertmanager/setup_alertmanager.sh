#!/usr/bin/env bash
# Entrada compatible con el nombre anterior; usar como lab (no sudo).
set -euo pipefail
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/script.sh" "$@"
