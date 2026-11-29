#!/usr/bin/env bash
# Pruebas simuladas de integración. Ejecutar fuera de las corridas experimentales.
set -euo pipefail
usage() {
    cat <<'EOF'
Uso: ./alerta_test.sh [--ttft | --cpu | --ram | --ollama | --proxy | --all]...
  --ttft    OllamaTTFTSLOViolation
  --cpu     HighCPUUsage
  --ram     LowAvailableMemory
  --ollama  OllamaServiceUnavailable
  --proxy   OllamaProxyUnavailable
  --all     Todas las alertas (también por defecto)
  --help    Mostrar ayuda
Todas las pruebas son simuladas; no generan carga ni detienen servicios.
EOF
}
[[ $# -gt 0 ]] || set -- --all
TTFT=0 CPU=0 RAM=0 OLLAMA=0 PROXY=0
for arg in "$@"; do
    case "$arg" in
        --all) TTFT=1; CPU=1; RAM=1; OLLAMA=1; PROXY=1 ;;
        --ttft) TTFT=1 ;;
        --cpu) CPU=1 ;;
        --ram) RAM=1 ;;
        --ollama) OLLAMA=1 ;;
        --proxy) PROXY=1 ;;
        --help|-h) usage; exit 0 ;;
        *) echo "Bandera desconocida: $arg" >&2; usage >&2; exit 2 ;;
    esac
done
for cmd in sudo jq curl systemctl journalctl mktemp; do
    command -v "$cmd" >/dev/null || { echo "Falta: $cmd" >&2; exit 1; }
done
sudo -v
for service in prometheus alertmanager alertmanager-webhook; do
    systemctl is-active --quiet "$service.service" || { echo "Servicio inactivo: $service" >&2; exit 1; }
done
ID=$(cat /proc/sys/kernel/random/uuid)
RULE="/etc/prometheus/rules/zz_alerta_test_${ID}.yml"
GROUP="alerta_test_${ID}"
TMP=$(mktemp)
INSTALLED=0
reload_prom() {
    sudo promtool check config /etc/prometheus/prometheus.yml >/dev/null &&
    sudo systemctl kill -s HUP --kill-whom=main prometheus.service
}
wait_group() {
    local expected=$1 end=$((SECONDS+30)) data
    while (( SECONDS < end )); do
        if data=$(curl -fsS --max-time 3 http://127.0.0.1:9090/api/v1/rules 2>/dev/null) &&
            jq -e --arg group "$GROUP" --argjson expected "$expected" '
                .status == "success" and (any(.data.groups[]; .name == $group) == $expected)
            ' <<< "$data" >/dev/null; then return 0; fi
        sleep 1
    done
    return 1
}
cleanup() {
    local rc=$?
    trap - EXIT
    if (( INSTALLED )); then
        if sudo rm -f -- "$RULE" && reload_prom && wait_group false; then
            echo "Reglas temporales eliminadas; configuración original conservada."
        else
            echo "[ERROR] No se confirmó la limpieza. Revisar $RULE y recargar Prometheus." >&2
            rc=1
        fi
    fi
    rm -f -- "$TMP"
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP
names=()
cat > "$TMP" <<EOF
groups:
  - name: $GROUP
    rules:
EOF
add_rule() {
    local name=$1 severity=$2
    names+=("$name")
    cat >> "$TMP" <<EOF
      - alert: $name
        expr: vector(1)
        for: 5s
        labels:
          severity: $severity
          simulation: "true"
          test_id: "$ID"
EOF
    if [[ $name == OllamaTTFTSLOViolation ]]; then
        echo '          experiment_id: "E15"' >> "$TMP"
    fi
    cat >> "$TMP" <<EOF
        annotations:
          summary: "Prueba simulada: $name"
          description: "Verificación del circuito de alertas; no representa una falla real."
EOF
}
if (( TTFT )); then add_rule OllamaTTFTSLOViolation critical; fi
if (( CPU )); then add_rule HighCPUUsage warning; fi
if (( RAM )); then add_rule LowAvailableMemory warning; fi
if (( OLLAMA )); then add_rule OllamaServiceUnavailable critical; fi
if (( PROXY )); then add_rule OllamaProxyUnavailable critical; fi
sudo promtool check rules "$TMP" >/dev/null
SINCE=$(date -u '+%Y-%m-%d %H:%M:%S UTC')
INSTALLED=1
sudo install -o root -g prometheus -m 640 "$TMP" "$RULE"
reload_prom
if ! wait_group true; then echo '[ERROR] Prometheus no cargó las reglas temporales.' >&2; exit 1; fi
printf 'Prueba simulada: %s\nEsperando notificaciones en journald...\n' "$ID"
# Todas las reglas seleccionadas se activan juntas. Un único plazo para el lote.
end=$((SECONDS+120))
declare -A found=()
OK=0
while :; do
    if ! records=$(sudo journalctl -u alertmanager-webhook.service --since "$SINCE" --no-pager -o cat | jq -Rc --arg id "$ID" '
        fromjson? | .received_at as $date
        | (.alerts // .notification.alerts // [])[]
        | select(.status == "firing" and .labels.test_id == $id and .labels.simulation == "true")
        | {received_at:$date, alertname:.labels.alertname, status, labels}
    '); then echo '[ERROR] No se pudo consultar el journal.' >&2; exit 1; fi
    for name in "${names[@]}"; do
        [[ ${found[$name]:-0} == 0 ]] || continue
        result=$(jq -c --arg name "$name" 'select(.alertname == $name)' <<< "$records")
        if [[ -n $result ]]; then
            printf '[OK] %s\n' "$name"
            jq . <<< "$result"
            found[$name]=1
            OK=$((OK+1))
        fi
    done
    (( OK == ${#names[@]} )) && break
    (( SECONDS >= end )) && break
    sleep 3
done
for name in "${names[@]}"; do
    if [[ ${found[$name]:-0} == 0 ]]; then echo "[FALLO] $name: sin notificación de esta prueba"; fi
done
printf '\nResultado: %s/%s notificaciones encontradas en journald.\n' "$OK" "${#names[@]}"
(( OK == ${#names[@]} ))
