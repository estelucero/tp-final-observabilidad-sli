# Ollama

Motor de inferencia 0.40.18 (versión registrada en `locust/results/20261128T032417-22396/ollama_version.txt`). `script.sh` descarga el instalador oficial, solicita la versión fijada, verifica la versión de la API, copia `override.conf` en `/etc/systemd/system/ollama.service.d/`, habilita y reinicia el servicio, descarga Qwen 2.5 1.5B y comprueba su identificador `65ec06548149` y cuantización Q4_K_M. Si el tag del modelo cambia, se detiene. No se sustituye automáticamente por otro modelo.

| Configuración | Función |
|---|---|
| User/Group=ollama | Ejecutar sin privilegios administrativos. |
| Restart=always / RestartSec=3 | Recuperar el servicio tras una interrupción, esperando tres segundos. |
| OLLAMA_HOST=127.0.0.1:11434 | Restringir la API a loopback. |
| OLLAMA_NUM_PARALLEL=1 | Configuración inicial; Locust modifica temporalmente el valor a 1, 2 o 4. |
| OLLAMA_MAX_QUEUE=512 | Límite de solicitudes en la cola interna. |
| OLLAMA_KEEP_ALIVE=-1 | Mantener el modelo cargado. |
| CUDA_VISIBLE_DEVICES / ROCR_VISIBLE_DEVICES / GGML_VK_VISIBLE_DEVICES=-1 | Medidas adicionales para evitar selección de aceleradores; utilizar una VM sin GPU expuesta y verificar CPU con ollama ps. |

El proxy fija num_ctx=4096 y num_predict=120; no se modifica el código de Ollama. El contexto de cada slot ocupa memoria adicional. El script de experimentos hace la precarga antes de cada escenario.

```bash
bash ollama/script.sh
ollama --version
ollama show qwen2.5:1.5b
systemctl cat ollama.service
ollama ps
```

Ejecutar desde la raíz del repositorio como lab. La descarga requiere Internet. El instalador oficial se obtiene en tiempo de ejecución, por lo que no está congelado byte por byte; la versión del servidor sí se comprueba.
