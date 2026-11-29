# Alertmanager y receptor local

Alertmanager 0.35.1 gestiona las alertas generadas por Prometheus. `script.sh` instala alertmanager y amtool desde la release fijada, verifica SHA-256, crea la cuenta de servicio, instala configuración, código del receptor y unidades, valida la configuración y comprueba ambos endpoints.

`alertmanager.yml` agrupa por alertname y experiment_id, espera 10 segundos antes del primer envío, 30 segundos entre actualizaciones y reenvía cada cinco minutos mientras sigue activa. El receptor local recibe HTTP POST en 127.0.0.1:9095/alerts y send_resolved=true permite notificar resoluciones. No hay clustering: `--cluster.listen-address=`. La API de Alertmanager escucha en 127.0.0.1:9093. Los datos se guardan en `/var/lib/alertmanager` y la configuración en `/etc/alertmanager`, con directorios 0750 y archivos 0640 según corresponda.

`receiver.py` utiliza Python estándar, valida JSON y registra received_at en UTC, status, receiver y alerts en una sola línea. Devuelve HTTP 200 al aceptar una notificación y ofrece GET /health. La salida se registra mediante journald. Se reconstruyó a partir del formato de los registros originales: no es una copia exacta del código de la VM. Las dos unidades usan la cuenta alertmanager, reinicio automático a los tres segundos, NoNewPrivileges, PrivateTmp y UMask=0027. El receptor se instala en `/usr/local/lib/alertmanager-webhook/receiver.py`.

`setup_alertmanager.sh` es un alias del instalador actual. `setup_alertmanager_original.sh` se conserva como referencia histórica: seleccionaba una versión dinámica, escribía también reglas de Prometheus y emitía JSON anidado; no ejecutarlo para reproducir el entorno actual.

`alerta_test.sh` crea reglas temporales con vector(1), etiquetas de simulación y un identificador único; verifica la notificación en el journal y retira las reglas al terminar. No genera carga ni detiene Ollama. Ejecutar fuera de los experimentos y una vez instalado Prometheus.

```bash
bash alertmanager/script.sh
bash alertmanager/alerta_test.sh --all
sudo journalctl -u alertmanager-webhook.service -o cat --no-pager
sudo -u alertmanager amtool check-config /etc/alertmanager/alertmanager.yml
```

Para exportar los registros a un archivo antes de apagar la VM:

```bash
sudo journalctl -u alertmanager-webhook.service --utc -o cat --no-pager > alertas_originales.jsonl
```

El conteo de notificaciones incluye reenvíos. No equivale a la cantidad de activaciones independientes. Conservar los registros junto con el intervalo de cada corrida.
