import asyncio
import logging
from app.config import LOG_FILE
from app.schemas import Measurement

logger = logging.getLogger(__name__)


class MeasurementStorage:
    def __init__(self):
        self.lock = asyncio.Lock()

    async def save(self, measurement: Measurement) -> None:
        async with self.lock:
            try:
                await asyncio.to_thread(self._append, measurement.model_dump_json())
            except OSError:
                logger.exception('No se pudo guardar la medicion %s', measurement.request_id)
                raise

    @staticmethod
    def _append(line: str) -> None:
        LOG_FILE.parent.mkdir(parents=True, exist_ok=True)
        with LOG_FILE.open('a', encoding='utf-8') as file:
            file.write(line + '\n')
