# Locust y ejecución de la matriz experimental

Locust 2.47.0, Python 3.12.3. Simula usuarios concurrentes en la misma VM. `script.sh` crea el entorno `.venv`, instala las versiones fijadas en `requirements.txt`, prepara `results/` y comprueba que el script experimental configure cinco minutos de carga. No crea un servicio systemd porque Locust solo se ejecuta durante las pruebas.

## Archivos

| Archivo o carpeta | Función |
|---|---|
| locustfile.py | Define usuarios, tarea HTTP, cabeceras, validación del escenario y respuesta NDJSON. |
| prompts.json | Conjunto fijo de prompts, rotados durante las solicitudes. |
| requirements.txt | Dependencias fijadas del generador de carga. |
| script.sh | Instalación del entorno virtual. |
| run_experiments.sh | Automatiza la matriz y almacena evidencias. |
| .experiments.lock | Evita dos ejecuciones del script al mismo tiempo. |
| results/ | Resultados separados por identificador UTC y PID. |

Cada usuario realiza una nueva solicitud al finalizar la anterior, sin espera artificial. El prompt incluye un prefijo único calculado a partir del run_id, escenario e índice para reducir la reutilización de prompts; no garantiza desactivar la caché. Se envía POST /api/generate al proxy local con streaming. Se valida el estado HTTP, el contenido y el mensaje done; los errores contenidos en NDJSON también cuentan como fallos. Las cabeceras identifican la combinación experimental. Los parámetros de modelo, contexto y salida se fijan en el proxy.

## Matriz

| Paralelismo | 1 usuario | 2 | 4 | 8 | 12 | 16 |
|---|---|---|---|---|---|---|
| 1 | E01 | E02 | E03 | E04 | E05 | E06 |
| 2 | E07 | E08 | E09 | E10 | E11 | E12 |
| 4 | E13 | E14 | E15 | E16 | E17 | E18 |

```bash
cd /home/lab/observabilidad/locust
./run_experiments.sh --verify E15     # 1 minuto; comprobación, no matriz final
./run_experiments.sh --experiment E06 # 5 minutos de un escenario
./run_experiments.sh --all           # 18 corridas de 5 minutos
```

El script solicita sudo para gestionar Ollama y mantiene la autorización durante la corrida. Espera que los gauges de espera y generación sean cero; crea el drop-in temporal `zz-experiment-parallel.conf`, reinicia Ollama antes de cada escenario, verifica el entorno real del proceso, precarga el modelo y comprueba su residencia y la disponibilidad del proxy. Ejecuta Locust en headless, con tasa de incorporación igual al número de usuarios, carga de cinco minutos y hasta 300 s para finalizar solicitudes activas. Entre escenarios deja 120 s de descanso. Al salir, intenta retirar el drop-in temporal y restaurar la configuración base. No ejecutar manualmente otra carga durante este proceso.

Antes de iniciar cada escenario registra el tamaño en bytes de measurements.jsonl; después de finalizar la carga y volver al estado inactivo copia el segmento nuevo y verifica sus etiquetas. El código de salida de Locust puede ser cero aunque existan fallos de solicitudes, por lo que también se deben revisar los CSV y estados individuales.

## Archivos de salida

`results/<run_id>/` contiene una copia de prompts.json, locustfile.py y run_experiments.sh, las versiones de Ollama y Locust, y `requirements.txt` generado por pip freeze. Cada escenario contiene:

| Archivo | Contenido |
|---|---|
| metadata.json | Run ID, escenario, usuarios, paralelismo, modo, duración, inicio UTC, salida de Locust UTC y código de salida. |
| measurements.jsonl | Mediciones individuales del proxy correspondientes al escenario. |
| locust_stats.csv | Estadísticas agregadas de solicitudes y latencias. |
| locust_stats_history.csv | Evolución temporal de las estadísticas. |
| locust_failures.csv | Fallos de solicitudes agrupados. |
| locust_exceptions.csv | Excepciones registradas por Locust. |
| locust.log | Salida de consola capturada por tee; puede no estar en Git debido a .gitignore. |
| parallel.txt | Valor comprobado en /proc del proceso Ollama. |
| ollama_ps.txt | Evidencia de residencia y procesador del modelo. |
| preload.json | Respuesta de la precarga del modelo. |

La corrida histórica 20261128T032417-22396 contiene los 18 escenarios. No modificar sus archivos para volver a experimentar: cada nueva ejecución usa una carpeta distinta. Las marcas temporales permiten consultar Grafana para cada escenario. El análisis estadístico se realiza en `../metrics`, no desde los histogramas de Locust.
