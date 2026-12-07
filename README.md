# Observabilidad de un servicio de inferencia autoalojado con Ollama

## 1. Descripción del proyecto

Este proyecto forma parte del Trabajo Final de Sistemas Operativos y Redes 2 de la Universidad Nacional de General Sarmiento (UNGS). Su objetivo es implementar un laboratorio de observabilidad que permita evaluar el rendimiento de un servicio de inferencia autoalojado mediante Ollama y relacionar sus tiempos de respuesta con el comportamiento de los recursos del sistema operativo.

El servicio monitoreado ejecuta el modelo de lenguaje Qwen 2.5 1.5B con cuantización Q4_K_M. Se busca conocer cómo influyen la concurrencia de usuarios y el paralelismo interno de Ollama en un entorno con recursos limitados, sin aceleración mediante GPU.

**Pregunta de investigación:** ¿Cuál es el nivel máximo de usuarios concurrentes que puede atender un servicio de inferencia autoalojado mediante Ollama, utilizando el modelo Qwen 2.5 1.5B con cuantización Q4_K_M y configurando `OLLAMA_NUM_PARALLEL` en 1, 2 y 4, manteniendo un tiempo hasta recibir el primer token (TTFT) en el percentil 95 inferior a dos segundos?

El aporte del trabajo consiste en disponer de un entorno reutilizable para generar carga, medir el rendimiento de un servicio de inferencia, detectar degradaciones mediante alertas e investigar sus posibles causas sin modificar el código fuente de Ollama.

## 2. Instalación

### 2.1. Entorno experimental y requisitos

Las siguientes características corresponden al entorno original y a las condiciones recomendadas para reproducirlo. No constituyen requisitos mínimos universales de Ollama.

| Recurso                            | Configuración                                                                                                               |
| ---------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| Procesador anfitrión               | AMD Ryzen 5 3400G                                                                                                           |
| Memoria del anfitrión              | 16 GB DDR4                                                                                                                  |
| Virtualización                     | VirtualBox                                                                                                                  |
| Procesadores de la máquina virtual | 4 vCPU                                                                                                                      |
| Memoria de la máquina virtual      | 8 GB RAM                                                                                                                    |
| Sistema operativo                  | Ubuntu Server 24.04 LTS, AMD64                                                                                              |
| Almacenamiento                     | Sistema de archivos ext4; se recomienda un disco virtual de al menos 40 GiB y verificar el espacio efectivamente disponible |
| Aceleración mediante GPU           | No utilizada                                                                                                                |
| Swap                               | Deshabilitado                                                                                                               |
| Usuario de administración          | `lab`, con acceso a `sudo`                                                                                                  |
| Directorio del proyecto            | `/home/lab/observabilidad`                                                                                                  |
| Red                                | Servicios locales sobre la interfaz loopback (`127.0.0.1`)                                                                  |

Se requiere conexión a Internet para descargar las versiones de los servicios, sus dependencias y el modelo. La instalación debe realizarse en una máquina virtual dedicada, debido a que los scripts instalan paquetes, modifican configuraciones de systemd y reinician servicios. No se recomienda ejecutarlos en una máquina productiva.

Antes de instalar, comprobar el entorno:

```bash
uname -m
cat /etc/os-release
nproc
free -h
swapon --show
df -h /
python3 --version
```

El instalador exige Python 3.12.3 y que no existan áreas de swap activas. La configuración de la máquina virtual, el almacenamiento, la red y el acceso SSH se realiza previamente; `init.sh` no modifica el hipervisor ni deshabilita swap automáticamente.

### 2.2. Herramientas y versiones

Las versiones de los componentes se centralizan en [`versions.env`](versions.env). Las dependencias de Python se encuentran en los archivos `requirements.txt` de cada componente.

| Componente          | Versión                             | Puerto local                      | Documentación                            |
| ------------------- | ----------------------------------- | --------------------------------- | ---------------------------------------- |
| Python              | 3.12.3                              | —                                 | Entorno base                             |
| Ollama              | 0.40.18                             | 11434                             | [Ollama](ollama/README.md)               |
| Qwen 2.5 1.5B       | Q4_K_M                              | —                                 | [Modelo e inferencia](ollama/README.md)  |
| FastAPI             | 0.165.0                             | 8000 (proxy)                      | [Proxy](proxy/README.md)                 |
| Uvicorn             | 0.54.0                              | 8000 (proxy)                      | [Proxy](proxy/README.md)                 |
| HTTPX               | 0.29.0                              | —                                 | [Proxy](proxy/README.md)                 |
| Prometheus Client   | 0.26.0                              | 8000 (`/metrics`)                 | [Proxy](proxy/README.md)                 |
| Node Exporter       | 1.13.1                              | 9100                              | [Node Exporter](node_exporter/README.md) |
| Prometheus          | 3.16.0                              | 9090                              | [Prometheus](prometheus/README.md)       |
| Alertmanager        | 0.35.1                              | 9093                              | [Alertmanager](alertmanager/README.md)   |
| Receptor de alertas | Python 3.12.3 (biblioteca estándar) | 9095                              | [Webhook](alertmanager/README.md)        |
| Grafana OSS         | 13.3.2                              | 3000                              | [Grafana](grafana/README.md)             |
| Locust              | 2.47.0                              | Sin interfaz web en modo headless | [Locust](locust/README.md)               |
| NumPy               | 2.3.5                               | —                                 | [Procesamiento](metrics/README.md)       |
| Matplotlib          | 3.10.8                              | —                                 | [Gráficos](metrics/README.md)            |

### 2.3. Preparación y configuración

Desde la cuenta `lab`, obtener el repositorio (se requiere autorización de acceso al repositorio privado):

```bash
cd /home/lab
git clone https://github.com/estelucero/tp-final-observabilidad-sli.git observabilidad
cd observabilidad
```

Si se utiliza una copia comprimida, extraerla en `/home/lab/observabilidad`. Los scripts y las unidades de systemd utilizan esta ruta. Instalar Git previamente si no se encuentra disponible.

Las configuraciones principales son las siguientes:

| Componente            | Configuración                                                                                                                                                                |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Ollama                | Modelo precargado, `OLLAMA_KEEP_ALIVE=-1`, `OLLAMA_MAX_QUEUE=512`, paralelismo base 1, modificado por el ejecutor experimental.                                              |
| Proxy                 | Un proceso Uvicorn, operaciones asíncronas, contexto de 4096 tokens, máximo de 120 tokens de salida, comprobación de disponibilidad cada 5 s con timeout de 3 s.             |
| Prometheus            | Recolección y evaluación cada 5 s, timeout de scraping de 4 s, retención de 30 días.                                                                                         |
| Grafana               | Fuente de datos Prometheus, tablero de 15 paneles, autenticación habilitada y acceso anónimo y registro autónomo deshabilitados.                                             |
| Alertmanager          | Agrupación por nombre de alerta e identificador experimental, espera inicial de 10 s, intervalo de agrupación de 30 s, repetición cada 5 min y notificación de resoluciones. |
| Servicios del sistema | Unidades systemd, cuentas de ejecución sin privilegios administrativos, permisos restrictivos y políticas de reinicio según cada servicio.                                   |

Consultar los README individuales para conocer las rutas de instalación, los archivos de configuración y las directivas de seguridad correspondientes. Las versiones de los servicios se fijan explícitamente, pero no se dispone de una imagen inmutable del sistema operativo ni de un bloqueo completo de todas las dependencias transitivas.

## 3. Herramientas y arquitectura experimental

La arquitectura se divide en tres flujos: carga e inferencia, observabilidad y procesamiento posterior de resultados. Todos los componentes se ejecutan dentro de la misma máquina virtual y se comunican localmente.

![Arquitectura](./img/arquitectura.png)

- **Ollama:** ejecuta el modelo y genera respuestas progresivamente mediante streaming.
- **Proxy de instrumentación:** desarrollado en Python con FastAPI, reenvía solicitudes a Ollama, registra TTFT, TPOT, duración y estado de cada solicitud, y expone métricas a Prometheus. Valida las cabeceras experimentales antes de reenviar las solicitudes.
- **Node Exporter:** obtiene información del sistema operativo mediante interfaces del kernel, principalmente `/proc` y `/sys`, incluyendo CPU, memoria y actividad de intercambio.
- **Prometheus:** recopila y almacena métricas en una base de datos de series temporales (TSDB) y evalúa las reglas de alerta.
- **Grafana:** permite observar en un mismo tablero los indicadores de servicio, las solicitudes y los recursos del sistema operativo.
- **Alertmanager:** agrupa y distribuye las alertas de Prometheus hacia un receptor HTTP local, que registra las notificaciones en journald.
- **Locust:** genera solicitudes concurrentes y conserva estadísticas de cada corrida experimental. No se ejecuta como servicio permanente.
- **Metrics:** procesa las mediciones individuales mediante NumPy y genera archivos CSV y gráficos comparativos con Matplotlib.

### Organización del repositorio

```text
observabilidad/
├── README.md
├── init.sh
├── common.sh
├── versions.env
├── ollama/          # Motor de inferencia y configuración
├── proxy/           # API, instrumentación y persistencia de mediciones
├── node_exporter/   # Métricas del sistema operativo
├── prometheus/      # Recolección, almacenamiento y reglas de alerta
├── alertmanager/    # Gestión de alertas y receptor HTTP
├── grafana/         # Fuente de datos y tablero
├── locust/          # Generador de carga y resultados originales
└── metrics/         # Procesamiento estadístico y resultados derivados
```

Cada componente dispone de un `script.sh` de instalación y un README con su configuración y organización interna.

## 4. Ejecución

### 4.1. Inicialización del entorno

```bash
cd /home/lab/observabilidad
bash init.sh
```

El archivo [`init.sh`](init.sh) valida el entorno, instala las herramientas base y ejecuta los scripts de cada componente en el siguiente orden: Ollama, proxy, Node Exporter, Alertmanager, Prometheus, Grafana, Locust y Metrics. El archivo `common.sh` contiene funciones compartidas para instalar binarios, verificar descargas cuando corresponde, crear usuarios, preparar entornos virtuales y administrar unidades systemd.

Los scripts solicitan `sudo` cuando es necesario; no ejecutar `init.sh` como root. La configuración de Grafana requiere las credenciales de administración o un token válido mediante `GRAFANA_TOKEN`. Cambiar la contraseña inicial y no almacenar credenciales en el repositorio.

La instalación no ejecuta las pruebas de carga ni elimina los resultados históricos. Si una versión fijada no está disponible o una comprobación falla, debe revisarse el error antes de continuar; no sustituir automáticamente las versiones por otras distintas.

Cada componente puede instalarse individualmente, por ejemplo:

```bash
bash prometheus/script.sh
```

### 4.2. Verificación y acceso a Grafana

```bash
systemctl status ollama ollama-proxy node_exporter prometheus grafana-server alertmanager alertmanager-webhook --no-pager
curl -fsS http://127.0.0.1:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health}'
ss -ltn
```

Verificar que los tres objetivos de recolección de Prometheus (`prometheus`, `node_exporter` y `ollama_proxy`) se encuentren disponibles.

Para acceder desde el anfitrión, si se configuró previamente el reenvío NAT del puerto 2222 al puerto SSH 22 de la VM, ejecutar:

```bash
ssh -N -p 2222 -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 -L 9093:127.0.0.1:9093 lab@127.0.0.1
```

Abrir `http://127.0.0.1:3000` para Grafana, `http://127.0.0.1:9090` para Prometheus y `http://127.0.0.1:9093` para Alertmanager.

### 4.3. Pruebas de carga

```bash
cd /home/lab/observabilidad/locust
./run_experiments.sh --verify E15
./run_experiments.sh --experiment E06
./run_experiments.sh --all
```

El primer comando ejecuta una comprobación funcional de un minuto; el segundo realiza una corrida de cinco minutos de un escenario; el tercero ejecuta las 18 combinaciones de la matriz experimental. Son alternativas de ejecución: no es necesario correr el escenario individual antes de la matriz completa.

El script configura el paralelismo mediante un archivo adicional de systemd, reinicia Ollama, precarga el modelo, verifica el estado del servicio y ejecuta Locust. Cada ejecución genera un identificador diferente para conservar los resultados anteriores. No ejecutar otras cargas simultáneamente.

### 4.4. Procesamiento de los resultados

Para reproducir el análisis de la corrida original:

```bash
cd /home/lab/observabilidad/metrics
.venv/bin/python main.py --run ../locust/results/20261128T032417-22396
```

Para analizar una nueva corrida completa, reemplazar el identificador por el correspondiente. El programa requiere los 18 escenarios y genera un CSV consolidado y cinco gráficos. Al procesar nuevamente el mismo identificador se pueden reemplazar los archivos derivados de su carpeta `general/`, pero no se modifican las mediciones originales. Si se desea conservar los gráficos históricos sin cambios, realizar antes una copia de esa carpeta.

## 5. Datos experimentales

La corrida original se realizó el 28 de noviembre de 2026 y se identifica como `20261128T032417-22396`. Sus datos se conservan en [`locust/results/20261128T032417-22396/`](locust/results/20261128T032417-22396/).

### 5.1. Datos originales

Cada directorio `E01` a `E18` contiene los archivos correspondientes a un escenario:

| Archivo                    | Contenido                                                                                                                            |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| `measurements.jsonl`       | Mediciones individuales obtenidas por el proxy: TTFT, TPOT, duración, tokens generados, estado, identificadores y marcas temporales. |
| `metadata.json`            | Identificación de la corrida, usuarios, paralelismo, inicio, finalización de Locust, duración configurada y código de salida.        |
| `locust_stats.csv`         | Estadísticas agregadas generadas por Locust.                                                                                         |
| `locust_stats_history.csv` | Evolución temporal de las estadísticas de Locust.                                                                                    |
| `locust_failures.csv`      | Registro de fallos de solicitudes.                                                                                                   |
| `locust_exceptions.csv`    | Registro de excepciones.                                                                                                             |
| `parallel.txt`             | Evidencia del valor efectivo de paralelismo.                                                                                         |
| `ollama_ps.txt`            | Estado del modelo cargado.                                                                                                           |
| `preload.json`             | Respuesta de la precarga del modelo.                                                                                                 |

La carpeta de la corrida también conserva copias de los prompts, del código del generador, del script experimental, de las versiones y de las dependencias registradas. El script genera además `locust.log` durante nuevas ejecuciones; este archivo no se conserva en todos los escenarios versionados debido a las exclusiones de Git.

El proxy almacena sus registros durante la ejecución en `proxy/data/measurements.jsonl`. El ejecutor copia únicamente el segmento asociado a cada escenario a su correspondiente carpeta de resultados. Las métricas históricas de infraestructura se almacenan en la TSDB de Prometheus y las notificaciones se registran en journald; estos datos no se reconstruyen ejecutando `metrics/main.py` y no se incluye una copia íntegra de dichos almacenes en el repositorio.

### 5.2. Datos generados durante el análisis

Los archivos derivados se encuentran en [`metrics/results/20261128T032417-22396/general/`](metrics/results/20261128T032417-22396/general/).

| Archivo                                                                                  | Contenido                                                                                                         |
| ---------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| [`results.csv`](metrics/results/20261128T032417-22396/general/results.csv)               | Matriz consolidada: conteos, percentiles, latencia, tasa de errores, tokens y cumplimiento del SLO por escenario. |
| [`ttft_p50_s.png`](metrics/results/20261128T032417-22396/general/ttft_p50_s.png)         | Mediana del tiempo hasta el primer token.                                                                         |
| [`ttft_p95_s.png`](metrics/results/20261128T032417-22396/general/ttft_p95_s.png)         | Percentil 95 del TTFT y umbral del SLO.                                                                           |
| [`tpot_p50_ms.png`](metrics/results/20261128T032417-22396/general/tpot_p50_ms.png)       | Mediana del tiempo por token de salida.                                                                           |
| [`tpot_p95_ms.png`](metrics/results/20261128T032417-22396/general/tpot_p95_ms.png)       | Percentil 95 del tiempo por token de salida.                                                                      |
| [`duration_p95_s.png`](metrics/results/20261128T032417-22396/general/duration_p95_s.png) | Percentil 95 de la duración total de las solicitudes.                                                             |

Los CSV de Locust corresponden a las salidas originales de la herramienta de carga; el CSV consolidado y los gráficos de `metrics/` se generan posteriormente a partir de las mediciones individuales. No deben confundirse ambos conjuntos de datos.

## 6. Metodología

### 6.1. Escenarios experimentales

Se realizaron 18 corridas, combinando seis niveles de concurrencia con tres configuraciones de procesamiento simultáneo de solicitudes en Ollama.

| `OLLAMA_NUM_PARALLEL` | 1 usuario | 2 usuarios | 4 usuarios | 8 usuarios | 12 usuarios | 16 usuarios |
| --------------------- | --------- | ---------- | ---------- | ---------- | ----------- | ----------- |
| 1                     | E01       | E02        | E03        | E04        | E05         | E06         |
| 2                     | E07       | E08        | E09        | E10        | E11         | E12         |
| 4                     | E13       | E14        | E15        | E16        | E17         | E18         |

Cada combinación se ejecutó una vez, con cinco minutos de generación de carga y dos minutos de descanso entre escenarios, además del tiempo necesario para finalizar las solicitudes pendientes y preparar el servicio. Se mantuvieron constantes los recursos de hardware, el modelo, la cuantización, el contexto configurado y el máximo de 120 tokens de salida. Se utilizó un conjunto fijo de prompts de aproximadamente 150 tokens como objetivo de diseño, sin asumir que todos tienen exactamente esa longitud después de su tokenización y de incorporar el prefijo experimental.

Cada usuario simulado envía una nueva solicitud al finalizar la anterior, sin una espera artificial. Antes de iniciar cada escenario se reinicia el servicio de inferencia y se precarga el modelo para evitar incorporar su carga inicial a las mediciones. El prefijo variable de cada solicitud busca reducir la reutilización de prompts, aunque no garantiza eliminar todos los efectos de la caché.

### 6.2. Indicadores de nivel de servicio y medición

Los indicadores de nivel de servicio (SLI) seleccionados son:

| Indicador                    | Procedimiento                                                                                                                                                                                |
| ---------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| TTFT (Time to First Token)   | Tiempo entre el inicio de la medición en el proxy y la recepción del primer fragmento con texto generado.                                                                                    |
| TPOT (Time per Output Token) | Estimación del tiempo promedio por token posterior al primero: diferencia entre el instante del último y primer fragmento con texto, dividida por la cantidad de tokens generados menos uno. |
| Disponibilidad               | Proporción de comprobaciones exitosas de la API de Ollama mediante `/api/tags`. No garantiza por sí misma que una inferencia finalice correctamente.                                         |
| Tasa de errores              | Proporción de solicitudes fallidas respecto de las exitosas y fallidas; las cancelaciones se contabilizan por separado.                                                                      |

Como métricas complementarias se registran la duración total, los tokens generados, las solicitudes recibidas, en espera y en generación, la utilización de CPU, la memoria RAM disponible y la actividad de swapping. El indicador de espera del proxy incluye solicitudes que todavía no recibieron texto, tanto encoladas como en procesamiento inicial; no representa directamente la cola interna de Ollama.

**Objetivo de nivel de servicio (SLO): TTFT p95 inferior a 2 segundos.** El objetivo se evalúa por escenario experimental. No se definieron objetivos independientes para los restantes indicadores ni se implementó una política de presupuesto de errores (_error budget_).

Durante las pruebas, Prometheus estima percentiles a partir de histogramas para visualizar el servicio y evaluar alertas. El análisis definitivo se realiza con NumPy sobre las mediciones individuales válidas de solicitudes exitosas. Para un conjunto ordenado de `n` observaciones, la posición del percentil `p` se calcula como `(n - 1) * p / 100`, aplicando interpolación lineal si la posición queda entre dos valores. El p50 representa la mediana y el p95 caracteriza las latencias elevadas. El cálculo posterior evita la aproximación adicional que introducen los intervalos de los histogramas.

### 6.3. Criterios de alerta

Las reglas se encuentran en [`prometheus/rules/ollama_alerts.yml`](prometheus/rules/ollama_alerts.yml).

| Alerta                     | Condición                                                                  | Persistencia | Severidad   |
| -------------------------- | -------------------------------------------------------------------------- | ------------ | ----------- |
| `OllamaTTFTSLOViolation`   | TTFT p95 estimado >= 2 s, calculado sobre una ventana de métricas de 1 min | 30 s         | Crítica     |
| `OllamaServiceUnavailable` | Comprobación de disponibilidad de Ollama fallida                           | 15 s         | Crítica     |
| `HighCPUUsage`             | CPU no inactiva > 90 %, calculada sobre 1 min                              | 1 min        | Advertencia |
| `LowAvailableMemory`       | Memoria RAM disponible < 15 %                                              | 1 min        | Advertencia |
| `OllamaProxyUnavailable`   | Prometheus no puede recolectar las métricas del proxy                      | 15 s         | Crítica     |

Prometheus evalúa las reglas y Alertmanager envía las notificaciones al receptor local. La ventana de cálculo y la persistencia de la regla del TTFT corresponden a la detección operativa de alertas; no modifican el criterio experimental del SLO. Los registros del receptor pueden consultarse mediante:

```bash
sudo journalctl -u alertmanager-webhook.service
```

## 7. Resultados y limitaciones

### 7.1. Resultados principales

En la corrida original se registraron 728 solicitudes exitosas, sin errores ni cancelaciones en las mediciones consolidadas. Sin embargo, ninguno de los 18 escenarios cumplió el objetivo de nivel de servicio. El menor TTFT p95 fue de 3,67 segundos, correspondiente al escenario E13, con un usuario concurrente y cuatro slots configurados.

| Escenario | Usuarios | Paralelismo | TTFT p95 (s) | TPOT p50 (ms/token) | Duración p95 (s) |
| --------- | -------: | ----------: | -----------: | ------------------: | ---------------: |
| E01       |        1 |           1 |         3,75 |               51,87 |             9,95 |
| E07       |        1 |           2 |         3,70 |               50,97 |             9,79 |
| E13       |        1 |           4 |         3,67 |               50,76 |             9,77 |
| E06       |       16 |           1 |       154,25 |               52,37 |           160,41 |
| E12       |       16 |           2 |       121,87 |               79,94 |           134,56 |
| E18       |       16 |           4 |       105,87 |              138,00 |           122,29 |

Fuente: `metrics/results/20261128T032417-22396/general/results.csv`. Se muestran escenarios representativos; el CSV conserva las 18 combinaciones.

![Comparación del TTFT p95](metrics/results/20261128T032417-22396/general/ttft_p95_s.png)

El gráfico del TTFT permite observar que los tiempos de espera aumentan junto con la concurrencia. Con un único usuario, modificar el paralelismo no produce diferencias considerables, porque los slots adicionales no aceleran por sí mismos el procesamiento de una única solicitud. En los escenarios de mayor concurrencia, incrementar el paralelismo reduce el TTFT y la duración total, aunque no alcanza el umbral establecido.

![Comparación del TPOT p50](metrics/results/20261128T032417-22396/general/tpot_p50_ms.png)

El gráfico del TPOT muestra que, al aumentar la cantidad de solicitudes procesadas simultáneamente, se incrementa el tiempo individual de generación por token. Por lo tanto, la reducción de la espera inicial debe interpretarse junto con la velocidad de generación de las respuestas.

**Respuesta a la pregunta de investigación:** bajo las condiciones de hardware, modelo y carga evaluadas, no se identificó ningún nivel de concurrencia que permitiera cumplir el SLO. Esto no significa que el servicio sea incapaz de responder solicitudes, sino que no consigue hacerlo dentro del objetivo de latencia establecido.

### 7.2. Comportamiento de la observabilidad

Durante las corridas, el tablero de Grafana permitió relacionar los tiempos de respuesta con la utilización de CPU, la memoria disponible y las solicitudes pendientes. Los cuatro procesadores virtuales alcanzaron niveles de utilización cercanos al 100 %, mientras que durante el intervalo de memoria analizado se mantuvo un margen considerable de RAM disponible.

Los registros originales de notificaciones analizados en el informe contienen 90 entradas de alertas: 53 correspondientes a `OllamaTTFTSLOViolation` y 37 a `HighCPUUsage`. De ellas, 56 se encontraban en estado `firing` y 34 en estado `resolved`. Estos valores incluyen notificaciones repetidas y no equivalen a 90 activaciones independientes. No se observaron entradas de las otras reglas en ese conjunto de registros.

La combinación de métricas de servicio y del sistema operativo permitió identificar la capacidad de procesamiento como la principal limitación observada. El uso de una arquitectura sin aceleración mediante GPU y la necesidad de realizar operaciones vectoriales y matriciales ayudan a interpretar los resultados. No obstante, no se midió de manera independiente el ancho de banda de memoria ni se cuantificó el tiempo dedicado a cada operación interna del modelo, por lo que no puede determinarse su contribución específica al cuello de botella.

### 7.3. Limitaciones y trabajo futuro

- Se evaluó un único modelo y una única cuantización sobre una máquina virtual con cuatro vCPU y 8 GB de RAM, sin GPU ni swap.
- Se realizó una sola corrida de cinco minutos por combinación; no se evaluó la variabilidad entre repeticiones independientes.
- Locust y los componentes de observabilidad compartieron los recursos de la misma VM con Ollama. No se midió de forma aislada su sobrecarga.
- El tráfico circuló por loopback; no se evaluaron los efectos de una red externa.
- La disponibilidad se comprobó mediante un endpoint de la API y los medidores de espera son externos al motor de inferencia.
- Los resultados no permiten generalizar directamente la capacidad del servicio a otros modelos, tamaños de prompts o configuraciones de hardware.

Como trabajo futuro se propone repetir las pruebas con aceleración mediante GPU, evaluar otras asignaciones de CPU, modelos y cuantizaciones, incorporar repeticiones independientes y separar el generador de carga del entorno de inferencia.

### 7.4. Alcance de la reproducción del repositorio

Los resultados históricos corresponden a la ejecución original. Los instaladores complementarios se reconstruyeron a partir de la documentación y los scripts disponibles; el receptor HTTP independiente es una reconstrucción compatible con el formato de los registros observados, no una copia verificada byte por byte del receptor originalmente instalado. La versión complementada del entorno fue revisada estáticamente, pero no se verificó una nueva instalación integral en Ubuntu Server ni la disponibilidad remota de todos los paquetes fijados. Por ello, antes de repetir las corridas deben comprobarse las versiones, configuraciones y funcionamiento de los servicios. Estas limitaciones de reproducción son independientes de los resultados históricos conservados.

## 8. Autores y contexto académico

- **Esteban Ezequiel Lucero:** autor principal y desarrollador.
- **Benjamín Chuquimango:** coautor y director académico.
- **Institución:** Universidad Nacional de General Sarmiento (UNGS), Instituto de Industria.
- **Carrera:** Licenciatura en Sistemas.
- **Asignatura:** Sistemas Operativos y Redes 2.
- **Contexto:** Trabajo Final, segundo cuatrimestre de 2026.

## 9. Estado y licencia

**Estado:** repositorio institucional privado, en revisión técnica y académica.

**Licencia:** pendiente de definición. No se incorpora una licencia al proyecto en esta etapa.

## 10. Citación

Pendiente de revisión académica y de la decisión sobre publicación del trabajo. No se establece todavía una referencia académica definitiva.
