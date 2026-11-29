# Grafana

Grafana OSS 13.3.2. Permite visualizar las métricas históricas de Prometheus y relacionar las latencias con el consumo de recursos.

`script.sh` configura el repositorio APT firmado, instala la versión exacta disponible y la mantiene con apt-mark hold para evitar actualizaciones accidentales. Conserva una copia del ini anterior, aplica `grafana-experimental.ini` al archivo `/etc/grafana/grafana.ini`, habilita y reinicia grafana-server, verifica la versión en `/api/health` y llama a `setup_grafana.sh`.

| Sección | Configuración | Propósito |
|---|---|---|
| server | protocol=http, http_addr=127.0.0.1, http_port=3000 | Acceso local mediante HTTP. |
| users | allow_sign_up=false | Impedir registro autónomo. |
| auth.anonymous | enabled=false | Requerir autenticación. |

`setup_grafana.sh` crea o valida la fuente Prometheus (UID prometheus, URL http://127.0.0.1:9090, access=proxy, intervalo 5s), comprueba su salud e importa el archivo `dashboard.json` con UID ollama-observability. Solicita contraseña de administrador sin mostrarla; también acepta GRAFANA_TOKEN, GRAFANA_USER, GRAFANA_URL y PROMETHEUS_URL. No se guardan contraseñas en Git. El paquete APT conserva su unidad systemd nativa.

El tablero contiene quince paneles: TTFT/TPOT p95, errores y disponibilidad, solicitudes en espera y generación, tokens/s, solicitudes/s, duración p95 y estado del servicio, CPU global/individual/por modo, RAM disponible/no disponible y swapping. La variable experiment permite elegir E01–E18. Las métricas globales no llevan etiqueta experimental: seleccionar el intervalo temporal de metadata.json. Los p95 son estimaciones móviles, no los percentiles finales de NumPy.

```bash
bash grafana/script.sh
bash grafana/setup_grafana.sh # volver a importar tablero, sin reinstalar
systemctl cat grafana-server.service
curl -fsS http://127.0.0.1:3000/api/health
```
