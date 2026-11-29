# Observabilidad de un servicio de inferencia autoalojado con Ollama

Trabajo final de Sistemas Operativos y Redes 2 — Universidad Nacional de General Sarmiento. El objetivo es determinar cuántos usuarios concurrentes puede atender Qwen 2.5 1.5B (Q4_K_M) manteniendo TTFT p95 < 2 segundos. El entorno original utiliza Ubuntu Server 24.04 AMD64, cuatro vCPU, 8 GB de RAM y no tiene swap ni aceleración GPU.

## Arquitectura

Locust envía solicitudes HTTP al proxy, que mide los tiempos y reenvía las respuestas de Ollama en streaming. Prometheus consulta las métricas del proxy y Node Exporter cada cinco segundos; Grafana las representa y Alertmanager recibe las alertas evaluadas por Prometheus y las envía al receptor local. Python procesa posteriormente las mediciones individuales, sin depender de las aproximaciones de los histogramas.

```mermaid
flowchart LR
 L[Locust] --> P[Proxy Python]
 P --> O[Ollama]
 M[Prometheus] -->|scrape| P
 M -->|scrape| N[Node Exporter]
 G[Grafana] -->|consultas| M
 M --> A[Alertmanager]
 A --> W[Webhook / journald]
 P --> J[JSONL]
 J --> R[Resultados Locust]
 R --> S[NumPy y Matplotlib]
```

## Componentes y versiones

Las versiones están centralizadas en [versions.env](versions.env). Los requisitos de Python se mantienen en los archivos requirements.txt originales. Las versiones de Ollama y Locust también constan en la carpeta de resultados de la corrida original.

| Componente | Versión | Puerto local | Documentación |
|---|---|---|---|
| Ollama | 0.40.18 | 11434 | [ollama](ollama/README.md) |
| Python | 3.12.3 | — | Ubuntu 24.04 |
| Proxy: FastAPI / Uvicorn / HTTPX / Prometheus Client | 0.165.0 / 0.54.0 / 0.29.0 / 0.26.0 | 8000 | [proxy](proxy/README.md) |
| Node Exporter | 1.13.1 | 9100 | [node_exporter](node_exporter/README.md) |
| Prometheus | 3.16.0 | 9090 | [prometheus](prometheus/README.md) |
| Alertmanager | 0.35.1 | 9093 | [alertmanager](alertmanager/README.md) |
| Receptor HTTP | Python 3.12.3 | 9095 | [alertmanager](alertmanager/README.md) |
| Grafana OSS | 13.3.2 | 3000 | [grafana](grafana/README.md) |
| Locust | 2.47.0 | Sin puerto en headless | [locust](locust/README.md) |
| NumPy / Matplotlib | 2.3.5 / 3.10.8 | — | [metrics](metrics/README.md) |

## Preparar la máquina virtual

Usar una VM dedicada con Ubuntu Server 24.04 AMD64, 4 vCPU, 8 GB RAM, al menos 40 GiB de disco virtual y suficiente espacio realmente asignado al sistema de archivos (`df -h /`). Configurar el usuario `lab` con acceso sudo. No ejecutar la instalación sobre una máquina productiva: los scripts reemplazan configuraciones de los servicios y los reinician. Verificar que `swapon --show` no devuelve áreas de intercambio. La instalación requiere Internet y acceso a los repositorios de paquetes. Las versiones fijadas deben estar disponibles; si no lo están, se detiene la instalación en vez de instalar una versión diferente. Las dependencias del SO y las transitivas de metrics no están congeladas mediante una imagen o lock completo.

Clonar desde el usuario lab, manteniendo las rutas utilizadas en las unidades systemd y el script experimental:

```bash
cd /home/lab
git clone https://github.com/estelucero/tp-final-observabilidad-sli.git observabilidad
cd observabilidad
bash init.sh
```

Si se utiliza la copia descargada en lugar de Git, extraerla y renombrar su directorio a `/home/lab/observabilidad`. Ejecutar como lab, sin `sudo` delante. Los scripts solicitan sudo cuando lo necesitan. Grafana solicita su contraseña de administrador o acepta `GRAFANA_TOKEN` mediante el entorno; en una instalación nueva, cambiar la contraseña inicial de Grafana antes de habilitar accesos externos. No publicar credenciales.

## Qué hace init.sh

Verifica sistema operativo, arquitectura, usuario, ruta, ausencia de swap y versión de Python; instala las herramientas base (curl, jq, certificados, Python/venv, tar, gzip, zstd, GPG y util-linux). Luego ejecuta el `script.sh` de cada componente, en este orden:

1. Ollama: instala la versión fijada, configura systemd y descarga/verifica el modelo.
2. Proxy: crea el entorno virtual, instala dependencias y activa el servicio.
3. Node Exporter: instala el binario y activa la exposición de métricas.
4. Alertmanager: instala el binario, configura receptor y ambos servicios.
5. Prometheus: instala binarios, configura scraping y reglas de alerta.
6. Grafana: instala la versión fijada y configura fuente de datos y tablero.
7. Locust: instala dependencias y prepara el ejecutor de pruebas.
8. Metrics: instala las bibliotecas de análisis.

`common.sh` concentra funciones de descarga con verificación SHA-256 cuando se dispone del listado oficial, creación de usuarios, instalación de unidades, entornos virtuales y comprobación HTTP. Se guardan copias `.pre-observabilidad` de configuraciones existentes gestionadas por los scripts. No se borran mediciones ni resultados existentes. El instalador no inicia pruebas de carga. Al finalizar verifica los tres targets de Prometheus. Un fallo detiene el script; revisar el mensaje y volver a ejecutar el componente afectado antes de continuar.

## Acceso y verificación

```bash
systemctl status ollama ollama-proxy node_exporter prometheus grafana-server alertmanager alertmanager-webhook --no-pager
curl -fsS http://127.0.0.1:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health}'
ss -ltn
```

Todos los endpoints de servicios se mantienen en loopback. Para visualizar Grafana desde el anfitrión mediante el reenvío NAT SSH de VirtualBox (puerto 2222 del anfitrión hacia 22 de la VM):

```bash
ssh -N -p 2222 -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 -L 9093:127.0.0.1:9093 lab@127.0.0.1
```

Abrir http://127.0.0.1:3000 en el anfitrión. El reenvío SSH debe configurarse previamente en VirtualBox; init.sh no configura el hipervisor ni SSH.

## Ejecutar los experimentos

```bash
cd /home/lab/observabilidad/locust
./run_experiments.sh --verify E15  # prueba funcional de un minuto
./run_experiments.sh --all         # matriz completa
```

La matriz tiene 18 escenarios: paralelismo 1, 2 y 4, cada uno con 1, 2, 4, 8, 12 y 16 usuarios. Cada corrida usa cinco minutos de carga, dos minutos de descanso entre escenarios y espera a que las solicitudes pendientes finalicen. El script reinicia Ollama y precarga el modelo antes de cada escenario. Los resultados se guardan en `locust/results/<run_id>/E01` a `E18`; los archivos de la ejecución original se conservan.

## Procesar los resultados

```bash
cd /home/lab/observabilidad/metrics
.venv/bin/python main.py --run ../locust/results/20261128T032417-22396
```

Cambiar el identificador por el de una nueva corrida completa si corresponde. El CSV y los cinco gráficos quedan en `metrics/results/<run_id>/general/`. No usar una corrida de verificación como si fuera la matriz completa. En la corrida original ninguno de los 18 escenarios cumplió el SLO; el menor TTFT p95 fue 3,67 s. Los resultados describen ese entorno, no todas las instalaciones de Ollama.

## Alcance de la reproducción

Se conserva el código experimental y los resultados del archivo entregado. Las configuraciones de instalación se reconstruyeron a partir de la documentación y los scripts disponibles; el receptor HTTP independiente se reconstruyó con el formato JSON observado en los registros, no es una copia verificada byte por byte del archivo instalado originalmente. Los scripts nuevos se validaron estáticamente, no mediante una instalación completa en Ubuntu. Las versiones de releases remotas no se descargaron en esta revisión. Verificar los servicios antes de repetir las pruebas. Los resultados históricos incluidos no se regeneran durante la instalación.
