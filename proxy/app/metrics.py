from prometheus_client import Counter, Gauge, Histogram

EXPERIMENT_LABELS = ("experiment_id", "concurrent_users", "ollama_num_parallel")

TTFT_BUCKETS = (
    .1, .25, .5, .75, 1, 1.25, 1.5, 1.75, 1.8, 1.9,
    1.95, 2, 2.05, 2.1, 2.2, 2.5, 3, 5, 10, 20, 30, 60, 120, 180, 300,
)
TTFT = Histogram('ollama_ttft_seconds', 'Tiempo hasta el primer fragmento', labelnames=EXPERIMENT_LABELS, buckets=TTFT_BUCKETS)
TPOT = Histogram('ollama_tpot_seconds', 'Tiempo medio por token posterior al primero',
                 labelnames=EXPERIMENT_LABELS, buckets=(.01, .025, .05, .075, .1, .15, .2, .25, .5, 1, 2, 5, 10))
REQUEST_DURATION = Histogram('ollama_request_duration_seconds', 'Duracion de la solicitud',
                             labelnames=EXPERIMENT_LABELS, buckets=(1, 2, 5, 10, 15, 20, 30, 60, 120, 180, 300, 600))
REQUESTS = Counter('ollama_requests_total', 'Solicitudes validas recibidas', EXPERIMENT_LABELS)
COMPLETED_REQUESTS = Counter('ollama_completed_requests_total', 'Solicitudes finalizadas', (*EXPERIMENT_LABELS, 'status'))
GENERATED_TOKENS = Counter('ollama_generated_tokens_total', 'Tokens en respuestas completadas', EXPERIMENT_LABELS)
WAITING = Gauge('ollama_waiting_requests', 'Solicitudes antes del primer texto')
GENERATING = Gauge('ollama_generating_requests', 'Solicitudes despues del primer texto')
AVAILABILITY = Gauge('ollama_service_available', 'Resultado de la ultima comprobacion de la API')
HEALTH_CHECKS = Counter('ollama_health_checks_total', 'Comprobaciones de disponibilidad', ['status'])
for status in ('success', 'error'):
    HEALTH_CHECKS.labels(status=status)


def initialize_experiment(labels: dict[str, str]) -> None:
    for metric in (TTFT, TPOT, REQUEST_DURATION, REQUESTS, GENERATED_TOKENS):
        metric.labels(**labels)
    for status in ("success", "error", "cancelled"):
        COMPLETED_REQUESTS.labels(**labels, status=status)
