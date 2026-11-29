#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$ROOT/versions.env"
[[ $(id -u) != 0 && $(id -un) == lab ]] || { echo 'Ejecutar como usuario lab, sin sudo delante del script.' >&2; exit 1; }
[[ "$ROOT" == /home/lab/observabilidad ]] || { echo 'Usar /home/lab/observabilidad para reproducir las rutas del experimento.' >&2; exit 1; }
sudo -v
account() {
    getent group "$1" >/dev/null || sudo groupadd --system "$1"
    id "$1" >/dev/null 2>&1 || sudo useradd --system --gid "$1" --no-create-home --shell /usr/sbin/nologin "$1"
}
unit() {
    backup_file "/etc/systemd/system/$(basename "$1")"
    sudo install -m 644 "$1" "/etc/systemd/system/$(basename "$1")"
    sudo systemctl daemon-reload
    sudo systemctl enable "$(basename "$1")"
    sudo systemctl restart "$(basename "$1")"
    sudo systemctl is-active --quiet "$(basename "$1")"
}
wait_http() {
    for ((i=0;i<90;i++)); do
        if curl -fsS --max-time 3 "$1" >/dev/null 2>&1; then return 0; fi
        sleep 2
    done
    echo "No responde: $1" >&2; return 1
}
release_install() (
    local repo=$1 name=$2 version=$3; shift 3
    local tmp archive base
    tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
    archive="$name-$version.linux-amd64.tar.gz"
    base="https://github.com/$repo/releases/download/v$version"
    cd "$tmp"
    curl -fL --retry 3 -o "$archive" "$base/$archive"
    curl -fL --retry 3 -o sha256sums.txt "$base/sha256sums.txt"
    awk -v f="$archive" '$2==f || $2=="*"f' sha256sums.txt > selected.sha256
    test -s selected.sha256
    sha256sum -c selected.sha256
    tar -xzf "$archive"
    for binary in "$@"; do
        sudo install -m 755 "$name-$version.linux-amd64/$binary" "/usr/local/bin/$binary"
    done
)
venv_install() {
    local dir=$1; shift
    test -f "$dir/requirements.txt"
    python3 -m venv "$dir/.venv"
    "$dir/.venv/bin/python" -m pip install -r "$dir/requirements.txt" "$@"
    "$dir/.venv/bin/python" -m pip check
}
backup_file() {
    local path=$1
    if sudo test -f "$path"; then
        sudo cp -an "$path" "$path.pre-observabilidad"
    fi
}
