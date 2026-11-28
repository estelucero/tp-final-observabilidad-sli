# Métricas experimentales — comparación general

Procesa E01–E18 desde los archivos metadata.json y measurements.jsonl guardados en los resultados de Locust. No consulta el proxy en ejecución, Prometheus ni journald.

```bash
python -m pip install -r requirements.txt
python main.py --run ../locust/results/20261128T032417-22396
```

Salida: `results/<run_id>/general/`, con `results.csv` y cinco PNG a 300 dpi: TTFT p50 y p95 (s), TPOT p50 y p95 (ms/token), duración total p95 (s). Eje X numérico de usuarios concurrentes; una serie por paralelismo. El umbral de 2 s se muestra únicamente en TTFT p95.

Los percentiles se calculan con NumPy (interpolación lineal) sobre solicitudes exitosas con mediciones válidas. El CSV conserva los conteos, marcas temporales, percentiles y añade duración p50 y p95. SLO estricto: TTFT p95 < 2 s. Los datos ausentes no se sustituyen por ceros. El programa exige las 18 combinaciones y verifica etiquetas e identificadores duplicados. Los gráficos no representan intervalos de confianza ni repeticiones.

Se eliminó la generación individual y las opciones --ecdf y --experiment. Los resultados antiguos no se borran: la salida nueva se guarda en general/.
