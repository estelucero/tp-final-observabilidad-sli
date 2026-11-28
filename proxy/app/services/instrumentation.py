from datetime import datetime, timezone
from time import perf_counter
from uuid import uuid4

from app import metrics
from app.config import MODEL
from app.schemas import Measurement, ExperimentContext


class Instrumentation:
    def __init__(self, t0: float, context: ExperimentContext):
        self.context = context
        self.labels = context.metric_labels()
        metrics.initialize_experiment(self.labels)
        self.t0 = t0
        self.started_at = datetime.now(timezone.utc).isoformat()
        self.request_id = uuid4().hex
        self.t1 = None
        self.tn = None
        self.tokens = None
        self.status = 'error'
        self.finished = False
        metrics.REQUESTS.labels(**self.labels).inc()
        metrics.WAITING.inc()

    def observe_chunk(self, chunk: dict, now: float) -> None:
        if chunk.get('response'):
            if self.t1 is None:
                self.t1 = now
                metrics.TTFT.labels(**self.labels).observe(self.t1 - self.t0)
                metrics.WAITING.dec()
                metrics.GENERATING.inc()
            self.tn = now
        if chunk.get('done') is True and not chunk.get('error'):
            tokens = chunk.get('eval_count')
            if not isinstance(tokens, int) or tokens < 0:
                raise ValueError('eval_count ausente o invalido')
            self.tokens = tokens
            self.status = 'success'

    def finish(self) -> Measurement:
        if self.finished:
            raise RuntimeError('Solicitud ya contabilizada')
        self.finished = True
        duration = perf_counter() - self.t0
        ttft = None if self.t1 is None else self.t1 - self.t0
        tpot = None
        if self.t1 is None:
            metrics.WAITING.dec()
        else:
            metrics.GENERATING.dec()
        if self.status == 'success':
            metrics.GENERATED_TOKENS.labels(**self.labels).inc(self.tokens or 0)
            if self.tokens is not None and self.tokens > 1 and self.tn is not None and self.t1 is not None:
                tpot = (self.tn - self.t1) / (self.tokens - 1)
                metrics.TPOT.labels(**self.labels).observe(tpot)
        metrics.COMPLETED_REQUESTS.labels(**self.labels, status=self.status).inc()
        metrics.REQUEST_DURATION.labels(**self.labels).observe(duration)
        return Measurement(**self.context.model_dump(), request_id=self.request_id, started_at=self.started_at,
                           timestamp=datetime.now(timezone.utc).isoformat(), model=MODEL,
                           status=self.status, ttft_seconds=ttft, tpot_seconds=tpot,
                           duration_seconds=duration, generated_tokens=self.tokens)
