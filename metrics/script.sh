#!/usr/bin/env bash
set -euo pipefail
DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$DIR/../common.sh"
venv_install "$DIR" "numpy==$NUMPY_VERSION" "matplotlib==$MATPLOTLIB_VERSION"
mkdir -p "$DIR/results"
