# Proxy de instrumentación

Aplicación Python 3.12.3 que mide el servicio desde fuera de Ollama. FastAPI 0.165.0 expone la API, Uvicorn 0.54.0 ejecuta ASGI, HTTPX 0.29.0 realiza peticiones asíncronas y Prometheus Client 0.26.0 mantiene las métricas. `requirements.txt` fija también las dependencias transitivas utilizadas en el entorno original.

## Instalación

`script.sh` crea `.venv`, instala los requisitos y verifica las dependencias con pip check. Crea `data/measurements.jsonl` sin truncar registros existentes, instala `ollama-proxy.service` en systemd, habilita el arranque automático y verifica `/metrics`. La unidad ejecuta como lab, en `/home/lab/observabilidad/proxy`, con un único worker y asyncio. El worker único evita dividir los contadores en procesos diferentes. Escucha en 127.0.0.1:8000. Restart=always y RestartSec=3 permiten recuperar el servicio; NoNewPrivileges, PrivateTmp y UMask=0027 restringen privilegios, temporales y permisos.

## Organización del código

```text
proxy/
├── app/
│   ├── main.py
│   ├── config.py
│   ├── dependencies.py
│   ├── schemas.py
│   ├── metrics.py
│   ├── routers/
│   │   ├── inference.py
│   │   └── monitoring.py
│   └── services/
│       ├── inference.py
│       ├── instrumentation.py
│       ├── availability.py
│       └── storage.py
├── data/measurements.jsonl   # generado en ejecución
├── .venv/                    # generado por script.sh
├── requirements.txt
├── ollama-proxy.service
└── script.sh
```

| Archivo | Responsabilidad |
|---|---|
| app/main.py | Crea FastAPI, administra el ciclo de vida, cliente HTTP y tarea de disponibilidad; registra routers. |
| config.py | URL Ollama, modelo, contexto, máximo de salida, tiempos de espera, escenarios y ruta de datos. |
| dependencies.py | Acceso a las dependencias compartidas de la aplicación. |
| schemas.py | Validación del cuerpo, cabeceras experimentales y modelo de medición. |
| metrics.py | Contadores, gauges, histogramas, etiquetas y buckets. |
| routers/inference.py | POST /api/generate, validación y comienzo de la medición. |
| routers/monitoring.py | Exposición HTTP de las métricas. |
| services/inference.py | Reenvía solicitud a Ollama, procesa NDJSON y transmite streaming. |
| services/instrumentation.py | Registra tiempos, estados, tokens y actualiza métricas. |
| services/availability.py | Consulta /api/tags y actualiza disponibilidad. |
| services/storage.py | Persiste JSONL, serializa escrituras mediante un lock asíncrono. |

## Configuración de la inferencia

El proxy fija Ollama en 127.0.0.1:11434, modelo qwen2.5:1.5b, num_ctx=4096, num_predict=120, keep_alive=-1 y streaming. El timeout de lectura es 300 segundos; el health check consulta /api/tags con timeout 3 s y espera 5 s entre comprobaciones. Esto mide accesibilidad de la API, no éxito de inferencia.

Las tres cabeceras X-Experiment-ID, X-Concurrent-Users y X-Ollama-Num-Parallel identifican la corrida. Si son parciales o inconsistentes se rechaza con HTTP 422; las peticiones sin cabeceras se consideran manuales. Estas cabeceras no cambian la configuración de Ollama.

El TTFT se mide hasta el primer fragmento no vacío desde el comienzo en el proxy. El TPOT se estima como (último fragmento - primer fragmento)/(eval_count - 1) para solicitudes exitosas con más de un token. Los fragmentos no necesariamente equivalen a tokens. La duración total incluye la espera y procesamiento hasta finalizar la medición. Las solicitudes en espera incluyen también prefill, por lo que no son una medida directa de la cola interna de Ollama.

## Salidas

`/metrics` expone histogramas TTFT, TPOT y duración; contadores de ingreso, finalización por estado y tokens generados; gauges globales de espera, generación y disponibilidad; contador de comprobaciones de salud. Las métricas experimentales llevan etiquetas de escenario, usuarios y paralelismo. Prometheus calcula estimaciones de p95 mediante buckets; el histograma de TTFT concentra límites alrededor de 2 s. Los contadores se reinician con el proceso.

`data/measurements.jsonl` conserva una línea por solicitud con experiment_id, concurrent_users, ollama_num_parallel, request_id, started_at, timestamp, model, status, ttft_seconds, tpot_seconds, duration_seconds y generated_tokens. Los tiempos están en segundos y las fechas en UTC. Locust copia únicamente el segmento correspondiente a cada escenario. No truncar ni enviar solicitudes manuales durante las corridas.

```bash
bash proxy/script.sh
curl -fsS http://127.0.0.1:8000/metrics
sudo journalctl -u ollama-proxy.service -n 30 --no-pager
```
