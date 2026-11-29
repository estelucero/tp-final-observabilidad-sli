# Prometheus

Versión 3.16.0. Recolecta las métricas del entorno y evalúa reglas de alerta.

`script.sh` crea el usuario de sistema prometheus, descarga y verifica la release AMD64, instala `prometheus` y `promtool`, copia las configuraciones, valida la sintaxis como el usuario del servicio e instala la unidad systemd. Los archivos de configuración son propiedad root:prometheus (0640); sus directorios 0750. El directorio de datos `/var/lib/prometheus` es propiedad prometheus:prometheus (0750), permitiendo escritura al servicio. No se elimina la TSDB existente.

`prometheus.yml` configura scrape_interval=5s, evaluation_interval=5s, scrape_timeout=4s, los tres targets locales (Prometheus:9090, Node Exporter:9100 y proxy:8000), la ruta `/etc/prometheus/rules/*.yml` y Alertmanager:9093. La unidad escucha en loopback, conserva datos durante 30 días, usa Restart=always/3s, NoNewPrivileges, PrivateTmp y UMask=0027. La retención no garantiza que haya espacio suficiente en disco.

`rules/ollama_alerts.yml` contiene las cinco reglas:

| Alerta | Condición | Persistencia |
|---|---|---|
| OllamaTTFTSLOViolation | p95 estimado >= 2 s, rate de 1 minuto, E01–E18 | 30 s |
| OllamaServiceUnavailable | Health check = 0 | 15 s |
| HighCPUUsage | CPU no inactiva > 90%, rate de 1 minuto | 1 min |
| LowAvailableMemory | RAM disponible < 15% | 1 min |
| OllamaProxyUnavailable | up del proxy = 0 | 15 s |

Las estimaciones de histogramas se utilizan para monitorización; el SLO final se evalúa con los registros individuales en metrics.

```bash
bash prometheus/script.sh
sudo -u prometheus promtool check config /etc/prometheus/prometheus.yml
curl -fsS http://127.0.0.1:9090/api/v1/rules | jq '.data.groups[].rules[] | {name,state,health}'
```
