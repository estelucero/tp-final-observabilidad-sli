from pathlib import Path

OLLAMA_URL = 'http://127.0.0.1:11434'
MODEL = 'qwen2.5:1.5b'
NUM_CTX = 4096
NUM_PREDICT = 120
KEEP_ALIVE = -1
HEALTH_INTERVAL = 5
HEALTH_TIMEOUT = 3
READ_TIMEOUT = 300
LOG_FILE = Path(__file__).resolve().parents[1] / 'data' / 'measurements.jsonl'

EXPERIMENT_USERS = (1, 2, 4, 8, 12, 16)
EXPERIMENT_PARALLEL = (1, 2, 4)
