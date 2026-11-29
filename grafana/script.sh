#!/usr/bin/env bash
set -euo pipefail
DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$DIR/../common.sh"
# Instalar únicamente la versión fijada; no recurrir a latest.
sudo install -d -m 755 /etc/apt/keyrings
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
curl -fsSL https://apt.grafana.com/gpg.key -o "$tmp/grafana.key"
gpg --batch --dearmor -o "$tmp/grafana.gpg" "$tmp/grafana.key"
sudo install -m 644 "$tmp/grafana.gpg" /etc/apt/keyrings/grafana.gpg
printf '%s\n' 'deb [signed-by=/etc/apt/keyrings/grafana.gpg] https://apt.grafana.com stable main' | sudo tee /etc/apt/sources.list.d/grafana.list >/dev/null
sudo apt-get update
pkg=$(apt-cache madison grafana | awk -F'|' -v v="$GRAFANA_VERSION" '{gsub(/^[ \t]+|[ \t]+$/, "", $2); if ($2==v || index($2,v"~")==1 || index($2,v"-")==1) {print $2; exit}}')
[[ -n $pkg ]] || { echo "Versión Grafana $GRAFANA_VERSION no disponible en APT" >&2; exit 1; }
sudo apt-get install -y "grafana=$pkg"
sudo apt-mark hold grafana
# Preservar archivo original y establecer las opciones activas por sección.
sudo cp -n /etc/grafana/grafana.ini /etc/grafana/grafana.ini.pre-observabilidad
sudo python3 - "$DIR/grafana-experimental.ini" <<'PYCODE'
import configparser, pathlib, sys, re
path=pathlib.Path('/etc/grafana/grafana.ini')
c=configparser.ConfigParser(interpolation=None); c.read(sys.argv[1])
lines=path.read_text().splitlines(); result=[]; section=None; written=set()
def finish():
    if section in c:
        for k,v in c[section].items():
            if (section,k) not in written: result.append(f'{k} = {v}'); written.add((section,k))
for line in lines:
    m=re.match(r'^\s*\[([^]]+)\]',line)
    if m: finish(); section=m.group(1); result.append(line); continue
    m=re.match(r'^\s*;?\s*([\w.]+)\s*=',line)
    if section in c and m and m.group(1) in c[section]:
        k=m.group(1)
        if (section,k) not in written: result.append(f'{k} = {c[section][k]}'); written.add((section,k))
    else: result.append(line)
finish()
for s in c.sections():
    if not any(a==s for a,b in written): result.extend(['',f'[{s}]',*[f'{k} = {v}' for k,v in c[s].items()]])
path.write_text('\n'.join(result)+'\n')
PYCODE
sudo systemctl enable grafana-server.service
sudo systemctl restart grafana-server.service
wait_http http://127.0.0.1:3000/api/health
curl -fsS http://127.0.0.1:3000/api/health | jq -e --arg v "$GRAFANA_VERSION" '.version==$v' >/dev/null
# El script original solicita contraseña o admite GRAFANA_TOKEN.
source "$DIR/setup_grafana.sh"
# El original define setup_grafana; invocarlo tras cargar sus funciones.
setup_grafana
