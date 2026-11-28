#!/usr/bin/env bash
set -Eeuo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
BASE="$PWD"
PROXY=http://127.0.0.1:8000
OLLAMA=http://127.0.0.1:11434
MODEL=qwen2.5:1.5b
MEASUREMENTS=/home/lab/observabilidad/proxy/data/measurements.jsonl
DROPIN=/etc/systemd/system/ollama.service.d/zz-experiment-parallel.conf
LOCUST="$BASE/.venv/bin/locust"
PYTHON="$BASE/.venv/bin/python"
RUN_ID="$(date -u +%Y%m%dT%H%M%S)-$$"
OUT="$BASE/results/$RUN_ID"
DURATION=10m
REST=120
MODE=${1:-}
SELECTED=${2:-}
case "$MODE" in
  --all) [[ $# == 1 ]] || exit 2 ;;
  --experiment|--verify) [[ $# == 2 && "$SELECTED" =~ ^E(0[1-9]|1[0-8])$ ]] || exit 2 ;;
  *) echo 'Uso: ./run_experiments.sh --all | --experiment E15 | --verify E15'; exit 2 ;;
esac
[[ "$MODE" != --verify ]] || DURATION=1m
for cmd in curl jq sudo systemctl flock ollama cmp; do command -v "$cmd" >/dev/null; done
[[ -x "$LOCUST" && -r "$MEASUREMENTS" && -f prompts.json ]]
exec 9>"$BASE/.experiments.lock"
flock -n 9 || { echo 'Ya hay una ejecución en curso'; exit 1; }
mkdir -p "$OUT"
# Ejecutar como lab, no como root. Autenticación inicial para systemd.
[[ $EUID != 0 ]] || { echo "Ejecutar como lab, sin sudo"; exit 2; }
sudo -v
sudo -n true
# Mantener vigente la autorización sudo durante la corrida (terminal abierta).
# Recuperar solamente un drop-in con el formato exacto generado por este script.
# El bloqueo ya fue adquirido: no modificar la configuración de otra corrida.
recover=0
if sudo test -e "$DROPIN" || sudo test -L "$DROPIN"; then
  if sudo test -L "$DROPIN" || ! sudo test -f "$DROPIN"; then
    echo "Drop-in inesperado: $DROPIN; revisar manualmente." >&2; exit 1
  fi
  for p in 1 2 4; do
    if printf '[Service]\nEnvironment="OLLAMA_NUM_PARALLEL=%s"\n' "$p" | sudo cmp -s - "$DROPIN"; then
      recover=1; break
    fi
  done
  if (( ! recover )); then
    echo "El archivo $DROPIN no coincide con el generado por el script; no se modifica." >&2; exit 1
  fi
  echo "Configuración temporal de una ejecución anterior detectada; se recuperará al preparar el escenario."
fi
changed=0
PARENT_PID=$$
( exec 9>&-; while sleep 30; do kill -0 "$PARENT_PID" 2>/dev/null || exit 0; sudo -n -v || exit 1; done ) &
KEEPALIVE_PID=$!
cleanup() {
  local rc=$?
  trap - EXIT
  if (( changed )); then
    sudo rm -f "$DROPIN" && sudo systemctl daemon-reload && sudo systemctl restart ollama.service && wait_for_ollama || {
      echo "No se pudo restaurar la configuración original de Ollama" >&2; rc=1;
    }
  fi
  kill "$KEEPALIVE_PID" 2>/dev/null || true
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
utc() { date -u +%Y-%m-%dT%H:%M:%S.%NZ; }
wait_idle() {
  local metrics
  for ((i=0;i<150;i++)); do
    if metrics=$(curl -fsS --max-time 5 "$PROXY/metrics") &&
       awk '/^ollama_waiting_requests / {w=1; a=$2} /^ollama_generating_requests / {g=1; b=$2} END {exit !(w && g && a==0 && b==0)}' <<< "$metrics"; then
      return 0
    fi
    sleep 2
  done
  echo 'El proxy no volvió al estado inactivo' >&2; return 1
}
wait_for_ollama() {
  echo 'Esperando API de Ollama...'
  for ((i=0;i<60;i++)); do
    if curl -fsS --max-time 2 "$OLLAMA/api/tags" >/dev/null 2>&1; then
      echo 'API de Ollama disponible'; return 0
    fi
    sleep 1
  done
  echo 'Ollama no responde en /api/tags' >&2
  sudo journalctl -u ollama.service -n 30 --no-pager >&2 || true
  return 1
}
wait_ready() {
  local metrics
  for ((i=0;i<60;i++)); do
    if metrics=$(curl -fsS --max-time 5 "$PROXY/metrics" 2>/dev/null) &&
       awk '/^ollama_service_available / {ok=($2==1)} END {exit !ok}' <<< "$metrics"; then
      return 0
    fi
    sleep 2
  done
  echo 'Proxy no disponible o health check fallido' >&2; return 1
}
prepare() {
  local parallel=$1 dir=$2
  wait_idle
  # Reinicio antes de cada escenario: elimina estado de runners anteriores.
  if (( recover )); then
    echo 'Recuperando configuración temporal anterior; el proxy está inactivo.'
    recover=0
  fi
  changed=1
  printf '[Service]\nEnvironment="OLLAMA_NUM_PARALLEL=%s"\n' "$parallel" | sudo tee "$DROPIN" >/dev/null
  sudo systemctl daemon-reload
  sudo systemctl restart ollama.service
  wait_for_ollama
  local pid
  pid=$(systemctl show ollama.service -p MainPID --value)
  sudo cat "/proc/$pid/environ" | tr '\0' '\n' | grep -Fx "OLLAMA_NUM_PARALLEL=$parallel" > "$dir/parallel.txt"
  jq -nc --arg model "$MODEL" '{model:$model,stream:false,keep_alive:-1}' |
    curl -fsS --max-time 300 "$OLLAMA/api/generate" -H 'Content-Type: application/json' -d @- > "$dir/preload.json"
  jq -e '.done == true and (.error == null)' "$dir/preload.json" >/dev/null
  ollama ps > "$dir/ollama_ps.txt"
  curl -fsS --max-time 10 "$OLLAMA/api/ps" | jq -e --arg m "$MODEL" '.models | any(.name == $m or .model == $m)' >/dev/null
  wait_ready
}
run_one() {
  local id=$1 parallel=$2 users=$3 dir="$OUT/$1" offset rc started ended
  mkdir -p "$dir"
  prepare "$parallel" "$dir"
  wait_idle
  offset=$(stat -c %s "$MEASUREMENTS")
  started=$(utc)
  echo "=== $id | paralelo=$parallel | usuarios=$users | $started ==="
  # Los errores de inferencia se registran; un rechazo de configuración aborta.
  rc=0
  "$LOCUST" -f locustfile.py --headless --host "$PROXY" \
    --experiment-id "$id" --ollama-num-parallel "$parallel" --run-id "$RUN_ID" \
    -u "$users" -r "$users" --run-time "$DURATION" --stop-timeout 300 \
    --exit-code-on-error 0 --csv "$dir/locust" 2>&1 | tee "$dir/locust.log" || rc=$?
  ended=$(utc)
  wait_idle
  [[ $(stat -c %s "$MEASUREMENTS") -ge "$offset" ]] || { echo 'JSONL truncado durante corrida' >&2; return 1; }
  tail -c "+$((offset+1))" "$MEASUREMENTS" > "$dir/measurements.jsonl"
  jq -nc --arg id "$id" --arg run "$RUN_ID" --arg start "$started" --arg end "$ended" --arg duration "$DURATION" --arg mode "$MODE" --argjson users "$users" --argjson parallel "$parallel" --argjson rc "$rc" \
    '{experiment_id:$id,run_id:$run,mode:$mode,concurrent_users:$users,ollama_num_parallel:$parallel,started_at:$start,locust_exited_at:$end,load_duration:$duration,locust_exit_code:$rc}' > "$dir/metadata.json"
  [[ $rc == 0 ]] || { echo "Locust terminó con código $rc" >&2; return "$rc"; }
  jq -e -s --arg id "$id" --argjson u "$users" --argjson p "$parallel" \
    'length > 0 and all(.[]; .experiment_id == $id and .concurrent_users == $u and .ollama_num_parallel == $p)' "$dir/measurements.jsonl" >/dev/null
  [[ -s "$dir/locust_stats.csv" ]] || return 1
  echo "Resultados: $dir"
}
cp prompts.json locustfile.py run_experiments.sh "$OUT/"
"$LOCUST" --version > "$OUT/locust_version.txt"
"$PYTHON" -m pip freeze > "$OUT/requirements.txt"
wait_for_ollama || { sudo systemctl start ollama.service; wait_for_ollama; }
ollama --version > "$OUT/ollama_version.txt"
index=0
for parallel in 1 2 4; do
  for users in 1 2 4 8 12 16; do
    index=$((index+1)); printf -v id 'E%02d' "$index"
    if [[ "$MODE" != --all && "$id" != "$SELECTED" ]]; then continue; fi
    run_one "$id" "$parallel" "$users"
    if [[ "$MODE" == --all && "$index" != 18 ]]; then
      echo "Descanso de $REST segundos"; sleep "$REST"
    fi
  done
done
