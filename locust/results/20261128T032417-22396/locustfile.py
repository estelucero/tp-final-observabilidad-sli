import hashlib
import json
import logging
import re
import time

import gevent
from itertools import count
from pathlib import Path

from locust import HttpUser, constant, events, task
from requests.exceptions import RequestException

BASE = Path(__file__).resolve().parent
PROMPTS = json.loads((BASE / 'prompts.json').read_text(encoding='utf-8'))
COUNTER = count()
LOG = logging.getLogger(__name__)
USERS = (1, 2, 4, 8, 12, 16)
PARALLEL = (1, 2, 4)

if not PROMPTS or any(not p.get('prompt') for p in PROMPTS):
    raise ValueError('prompts.json vacío o inválido')

@events.init_command_line_parser.add_listener
def arguments(parser):
    parser.add_argument('--experiment-id', required=True)
    parser.add_argument('--ollama-num-parallel', type=int, choices=PARALLEL, required=True)
    parser.add_argument('--run-id', required=True)

@events.init.add_listener
def validate(environment, **kwargs):
    o = environment.parsed_options
    if not re.fullmatch(r'E(?:0[1-9]|1[0-8])', o.experiment_id or ''):
        raise SystemExit('Experimento inválido')
    index = int(o.experiment_id[1:]) - 1
    if (o.ollama_num_parallel, o.num_users) != (PARALLEL[index // 6], USERS[index % 6]):
        raise SystemExit('Los parámetros no corresponden al experimento')
    if not o.headless:
        raise SystemExit('Utilizar --headless')
    LOG.info('Escenario %s: usuarios=%s paralelismo=%s run=%s', o.experiment_id, o.num_users, o.ollama_num_parallel, o.run_id)

class OllamaUser(HttpUser):
    wait_time = constant(0)

    def on_start(self):
        self.options = self.environment.parsed_options
        self.headers = {
            'X-Experiment-ID': self.options.experiment_id,
            'X-Concurrent-Users': str(self.options.num_users),
            'X-Ollama-Num-Parallel': str(self.options.ollama_num_parallel),
        }

    @task
    def generate(self):
        index = next(COUNTER)
        selected = PROMPTS[index % len(PROMPTS)]
        nonce = hashlib.sha256(f'{self.options.run_id}:{self.options.experiment_id}:{index}'.encode()).hexdigest()[:12]
        payload = {
            'model': 'qwen2.5:1.5b',
            'prompt': f'[{nonce}]\n{selected["prompt"]}',
            'stream': True,
        }
        started = time.perf_counter()
        with self.client.post('/api/generate', json=payload, headers=self.headers,
                              stream=True, catch_response=True, timeout=(5, 300),
                              name='/api/generate') as response:
            try:
                if response.status_code != 200:
                    status = response.status_code
                    response.failure(f'HTTP {status}')
                    if status in (400, 401, 403, 404, 405, 415, 422):
                        LOG.error('Solicitud rechazada: HTTP %s: %s', status, response.text[:1000])
                        self.environment.process_exit_code = 2
                        gevent.spawn(self.environment.runner.quit)
                    # Evitar un bucle agresivo de reintentos ante fallas rápidas.
                    gevent.sleep(1)
                    return
                done = False
                content = False
                for line in response.iter_lines():
                    if not line:
                        continue
                    fragment = json.loads(line)
                    if not isinstance(fragment, dict):
                        raise ValueError('Fragmento NDJSON inválido')
                    if fragment.get('error'):
                        response.failure('Error de inferencia: ' + str(fragment['error']))
                        gevent.sleep(1)
                        return
                    content |= bool(fragment.get('response'))
                    done |= fragment.get('done') is True
                if not done or not content:
                    response.failure('Stream incompleto o sin contenido')
                    gevent.sleep(1)
                else:
                    response.success()
            except (RequestException, ValueError) as exc:
                response.failure(str(exc))
                gevent.sleep(1)
            finally:
                # Locust normalmente mide hasta las cabeceras con stream=True.
                # Ajustar su estadística auxiliar al consumo completo del stream.
                response.request_meta['response_time'] = (time.perf_counter() - started) * 1000
                response.close()
