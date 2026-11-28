#!/usr/bin/env bash
# Configuración de Grafana ya instalado. Puede importarse desde deploy.sh.

build_dashboard() {
    cat <<'JSON'
{
"id": null,
"uid": "ollama-observability",
"title": "Observabilidad del servicio de inferencia",
"description": "Monitorización de Ollama y recursos de la máquina virtual.",
"tags": ["ollama","observabilidad","experimental"],
"timezone": "browser",
"schemaVersion": 39,
"version": 0,
"editable": true,
"refresh": "10s",
"time": {"from":"now-15m","to":"now"},
"templating": {"list":[{"name":"experiment","label":"Experimento","type":"custom","query":"E01,E02,E03,E04,E05,E06,E07,E08,E09,E10,E11,E12,E13,E14,E15,E16,E17,E18","multi":true,"includeAll":true,"allValue":"E(0[1-9]|1[0-8])","current":{"selected":true,"text":"All","value":"$__all"},"options":[{"text":"E01","value":"E01","selected":false},{"text":"E02","value":"E02","selected":false},{"text":"E03","value":"E03","selected":false},{"text":"E04","value":"E04","selected":false},{"text":"E05","value":"E05","selected":false},{"text":"E06","value":"E06","selected":false},{"text":"E07","value":"E07","selected":false},{"text":"E08","value":"E08","selected":false},{"text":"E09","value":"E09","selected":false},{"text":"E10","value":"E10","selected":false},{"text":"E11","value":"E11","selected":false},{"text":"E12","value":"E12","selected":false},{"text":"E13","value":"E13","selected":false},{"text":"E14","value":"E14","selected":false},{"text":"E15","value":"E15","selected":false},{"text":"E16","value":"E16","selected":false},{"text":"E17","value":"E17","selected":false},{"text":"E18","value":"E18","selected":false}]}]},
"panels": [
{"id":1,"type":"row","title":"Indicadores de nivel de servicio","collapsed":false,"panels":[],"gridPos":{"x":0,"y":0,"w":24,"h":1}},
{"id":2,"title":"TTFT p95 por experimento","description":"Percentil estimado en el último minuto; umbral del SLO: 2 s.","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":0,"y":1,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"histogram_quantile(0.95, sum by (le, experiment_id) (rate(ollama_ttft_seconds_bucket{experiment_id=~\"${experiment:regex}\"}[1m])))","legendFormat":"{{experiment_id}}","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"s","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false,"thresholdsStyle":{"mode":"line"}},"thresholds":{"mode":"absolute","steps":[{"color":"green","value":null},{"color":"red","value":2}]}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":3,"title":"TPOT p95 por experimento","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":12,"y":1,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"histogram_quantile(0.95, sum by (le, experiment_id) (rate(ollama_tpot_seconds_bucket{experiment_id=~\"${experiment:regex}\"}[1m])))","legendFormat":"{{experiment_id}}","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"suffix:s/token","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":4,"title":"Tasa de errores","description":"Errores entre solicitudes finalizadas con éxito o error; excluye cancelaciones.","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":0,"y":9,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"100 * sum by (experiment_id) (rate(ollama_completed_requests_total{experiment_id=~\"${experiment:regex}\",status=\"error\"}[1m])) / sum by (experiment_id) (rate(ollama_completed_requests_total{experiment_id=~\"${experiment:regex}\",status=~\"success|error\"}[1m]))","legendFormat":"{{experiment_id}}","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"percent","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false},"max":100},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":5,"title":"Disponibilidad del servicio","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":12,"y":9,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"100 * sum(rate(ollama_health_checks_total{status=\"success\"}[1m])) / sum(rate(ollama_health_checks_total[1m]))","legendFormat":"Disponibilidad","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"percent","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false},"max":100},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":6,"type":"row","title":"Comportamiento de las solicitudes","collapsed":false,"panels":[],"gridPos":{"x":0,"y":17,"w":24,"h":1}},
{"id":7,"title":"Solicitudes en espera y generación","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":0,"y":18,"w":24,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"ollama_waiting_requests","legendFormat":"En espera","range":true,"instant":false},{"refId":"B","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"ollama_generating_requests","legendFormat":"En generación","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"short","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":8,"title":"Throughput de generación","description":"Tokens contabilizados al completar solicitudes exitosas.","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":0,"y":26,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"sum by (experiment_id) (rate(ollama_generated_tokens_total{experiment_id=~\"${experiment:regex}\"}[1m]))","legendFormat":"{{experiment_id}}","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"suffix:tokens/s","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":9,"title":"Solicitudes recibidas por segundo","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":12,"y":26,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"sum by (experiment_id) (rate(ollama_requests_total{experiment_id=~\"${experiment:regex}\"}[1m]))","legendFormat":"{{experiment_id}}","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"reqps","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":10,"title":"Duración total p95","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":0,"y":34,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"histogram_quantile(0.95, sum by (le, experiment_id) (rate(ollama_request_duration_seconds_bucket{experiment_id=~\"${experiment:regex}\"}[1m])))","legendFormat":"{{experiment_id}}","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"s","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":11,"title":"Estado de disponibilidad de Ollama","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":12,"y":34,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"ollama_service_available","legendFormat":"Estado","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"short","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false},"max":1},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":12,"type":"row","title":"Recursos del sistema operativo","collapsed":false,"panels":[],"gridPos":{"x":0,"y":42,"w":24,"h":1}},
{"id":13,"title":"Utilización global de CPU","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":0,"y":43,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"100 * (1 - avg(rate(node_cpu_seconds_total{mode=\"idle\"}[1m])))","legendFormat":"CPU no inactiva","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"percent","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false,"thresholdsStyle":{"mode":"line"}},"max":100,"thresholds":{"mode":"absolute","steps":[{"color":"green","value":null},{"color":"red","value":90}]}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":14,"title":"Utilización por CPU virtual","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":12,"y":43,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"100 * (1 - rate(node_cpu_seconds_total{mode=\"idle\"}[1m]))","legendFormat":"CPU {{cpu}}","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"percent","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false},"max":100},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":15,"title":"Tiempo de CPU por modo","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":0,"y":51,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"100 * avg by (mode) (rate(node_cpu_seconds_total{mode=~\"user|system|idle|iowait\"}[1m]))","legendFormat":"{{mode}}","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"percent","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false},"max":100},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":16,"title":"Memoria RAM disponible","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":12,"y":51,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"node_memory_MemAvailable_bytes","legendFormat":"RAM disponible","range":true,"instant":false},{"refId":"B","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"node_memory_MemTotal_bytes","legendFormat":"RAM total","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"bytes","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":17,"title":"Porcentaje de RAM no disponible","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":0,"y":59,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)","legendFormat":"RAM no disponible","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"percent","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false,"thresholdsStyle":{"mode":"line"}},"max":100,"thresholds":{"mode":"absolute","steps":[{"color":"green","value":null},{"color":"red","value":85}]}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}},
{"id":18,"title":"Actividad de swapping","description":"","type":"timeseries","datasource":{"type":"prometheus","uid":"prometheus"},"gridPos":{"x":12,"y":59,"w":12,"h":8},"targets":[{"refId":"A","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"rate(node_vmstat_pswpin[1m])","legendFormat":"Swap in","range":true,"instant":false},{"refId":"B","datasource":{"type":"prometheus","uid":"prometheus"},"expr":"rate(node_vmstat_pswpout[1m])","legendFormat":"Swap out","range":true,"instant":false}],"fieldConfig":{"defaults":{"unit":"suffix:páginas/s","min":0,"color":{"mode":"palette-classic"},"custom":{"drawStyle":"line","lineWidth":2,"fillOpacity":10,"showPoints":"never","spanNulls":false}},"overrides":[]},"options":{"legend":{"showLegend":true,"displayMode":"list","placement":"bottom"},"tooltip":{"mode":"multi","sort":"none"}}}
]
}
JSON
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
