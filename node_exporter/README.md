# Node Exporter

Versión 1.13.1. Expone métricas globales del sistema operativo mediante `/metrics` en 127.0.0.1:9100. No mide exclusivamente el proceso Ollama.

`script.sh` crea el usuario y grupo de sistema `node_exporter` sin shell interactiva, descarga el paquete AMD64 de la release fijada, verifica SHA-256 e instala el binario en `/usr/local/bin`. Copia `node_exporter.service` en `/etc/systemd/system`, habilita, reinicia y verifica HTTP.

La unidad utiliza User/Group=node_exporter, Restart=always, RestartSec=3, NoNewPrivileges=true (evita nuevos privilegios), PrivateTmp=true (temporales aislados) y UMask=0027 (restringe permisos de archivos nuevos). El endpoint no se expone a la red externa.

Métricas principales: `node_cpu_seconds_total` por vCPU y modo, `node_memory_MemAvailable_bytes`, `node_memory_MemTotal_bytes`, `node_vmstat_pswpin` y `node_vmstat_pswpout`. La VM original no tenía swap, de modo que estas últimas son métricas de control.

```bash
bash node_exporter/script.sh
systemctl cat node_exporter.service
curl -fsS http://127.0.0.1:9100/metrics | grep '^node_memory_MemAvailable_bytes '
```
