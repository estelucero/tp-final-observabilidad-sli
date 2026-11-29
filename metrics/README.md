# Métricas experimentales — comparación general

Procesa E01–E18 desde los archivos metadata.json y measurements.jsonl guardados en los resultados de Locust. No consulta el proxy en ejecución, Prometheus ni journald.

```bash
python -m pip install -r requirements.txt
python main.py --run ../locust/results/20261128T032417-22396
```

Salida: `results/<run_id>/general/`, con `results.csv` y cinco PNG a 300 dpi: TTFT p50 y p95 (s), TPOT p50 y p95 (ms/token), duración total p95 (s). Eje X numérico de usuarios concurrentes; una serie por paralelismo. El umbral de 2 s se muestra únicamente en TTFT p95.

Los percentiles se calculan con NumPy (interpolación lineal) sobre solicitudes exitosas con mediciones válidas. El CSV conserva los conteos, marcas temporales, percentiles y añade duración p50 y p95. SLO estricto: TTFT p95 < 2 s. Los datos ausentes no se sustituyen por ceros. El programa exige las 18 combinaciones y verifica etiquetas e identificadores duplicados. Los gráficos no representan intervalos de confianza ni repeticiones.

Se eliminó la generación individual y las opciones --ecdf y --experiment. Los resultados antiguos no se borran: la salida nueva se guarda en general/.

## Instalación y organización

`script.sh` crea `.venv`, instala NumPy 2.3.5 y Matplotlib 3.10.8 desde requirements.txt y prepara results/. No inicia un servicio ni ejecuta las pruebas.

| Archivo | Responsabilidad |
|---|---|
| main.py | Lee argumentos, verifica la matriz, consolida CSV y genera gráficos. |
| loader.py | Lee metadata.json y JSONL; verifica etiquetas, estados e IDs únicos. |
| calculations.py | Calcula conteos, tasa de errores, percentiles y cumplimiento del SLO. |
| plots.py | Genera las cinco comparaciones por concurrencia y paralelismo. |
| results/ | CSV y figuras de cada run ID. |

Ejecutar desde metrics: `.venv/bin/python main.py --run ../locust/results/20261128T032417-22396`. Los cinco gráficos son ttft_p50_s.png, ttft_p95_s.png, tpot_p50_ms.png, tpot_p95_ms.png y duration_p95_s.png. Los valores de disponibilidad global se consultan en Prometheus/Grafana; no se infieren del CSV. Las solicitudes canceladas se contabilizan por separado y se excluyen del denominador de la tasa de errores. El p95 se calcula ordenando las observaciones y usando la posición (n-1)*0,95, interpolando entre valores vecinos cuando corresponde. No se debe confundir con la estimación de un histograma acumulativo.
