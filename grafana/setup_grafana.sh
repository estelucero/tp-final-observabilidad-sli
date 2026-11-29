#!/usr/bin/env bash
# Configuración de Grafana ya instalado. Puede importarse desde deploy.sh.

build_dashboard() {
    cat "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/dashboard.json"
}

setup_grafana() (
    set -euo pipefail
    local url="${GRAFANA_URL:-http://127.0.0.1:3000}"
    local prometheus="${PROMETHEUS_URL:-http://127.0.0.1:9090}"
    local user="${GRAFANA_USER:-admin}" password="${GRAFANA_PASSWORD:-}"
    local tmp status result
    command -v curl >/dev/null
    command -v jq >/dev/null
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT

    curl -fsS --max-time 10 "$url/api/health" | jq -e '.database == "ok"' >/dev/null
    if [[ -z ${GRAFANA_TOKEN:-} && -z $password ]]; then
        read -rsp 'Contraseña de Grafana: ' password
        echo >&2
    fi
    local -a auth
    if [[ -n ${GRAFANA_TOKEN:-} ]]; then
        auth=(-H "Authorization: Bearer $GRAFANA_TOKEN")
    else
        auth=(-u "$user:$password")
    fi
    grafana_api() {
        curl -fsS --max-time 30 "${auth[@]}" -H 'Content-Type: application/json' "$@"
    }

    echo 'Verificando datasource Prometheus...'
    status=$(curl -sS --max-time 30 "${auth[@]}" -o "$tmp/datasource.json" -w '%{http_code}' "$url/api/datasources/uid/prometheus")
    case "$status" in
        200)
            jq -e --arg url "$prometheus" '.type == "prometheus" and .url == $url and .access == "proxy"' "$tmp/datasource.json" >/dev/null || { echo 'Datasource incompatible; revisar configuración.' >&2; exit 1; }
            ;;
        404)
            jq -n --arg url "$prometheus" '{name:"Prometheus",uid:"prometheus",type:"prometheus",access:"proxy",url:$url,isDefault:true,jsonData:{timeInterval:"5s"}}' > "$tmp/create.json"
            grafana_api -X POST --data-binary "@$tmp/create.json" "$url/api/datasources" >/dev/null
            ;;
        *) echo "Error consultando datasource: HTTP $status" >&2; exit 1 ;;
    esac
    grafana_api "$url/api/datasources/uid/prometheus/health" | jq -e '(.status | ascii_upcase) == "OK"' >/dev/null

    echo 'Creando o actualizando tablero...'
    build_dashboard | jq '{dashboard:.,overwrite:true,message:"Despliegue experimental"}' > "$tmp/payload.json"
    result=$(grafana_api -X POST --data-binary "@$tmp/payload.json" "$url/api/dashboards/db")
    jq -e '.status == "success"' <<< "$result" >/dev/null
    grafana_api "$url/api/dashboards/uid/ollama-observability" | jq -e '{uid:.dashboard.uid,title:.dashboard.title,version:.dashboard.version,panels:([.dashboard.panels[]|select(.type != "row")]|length)} | select(.uid == "ollama-observability" and .panels == 15)'
    echo "Tablero: $url/d/ollama-observability"
)

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    case ${1:-} in
        --export) build_dashboard ;;
        '') setup_grafana ;;
        *) echo "Uso: $0 [--export]" >&2; exit 2 ;;
    esac
fi
