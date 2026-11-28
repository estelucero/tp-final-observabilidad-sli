import asyncio
import json
import logging
from time import perf_counter
from collections.abc import AsyncIterator

import httpx
from app import config
from app.schemas import InferenceRequest, ExperimentContext
from app.services.instrumentation import Instrumentation
from app.services.storage import MeasurementStorage

logger = logging.getLogger(__name__)


async def generate_stream(client: httpx.AsyncClient, request: InferenceRequest,
                          t0: float, storage: MeasurementStorage, context: ExperimentContext) -> AsyncIterator[str]:
    measurement = Instrumentation(t0, context)
    payload = {
        'model': config.MODEL, 'prompt': request.prompt, 'stream': True,
        'keep_alive': config.KEEP_ALIVE,
        'options': {'num_ctx': config.NUM_CTX, 'num_predict': config.NUM_PREDICT},
    }
    try:
        async with client.stream('POST', f'{config.OLLAMA_URL}/api/generate', json=payload) as upstream:
            upstream.raise_for_status()
            async for line in upstream.aiter_lines():
                if not line:
                    continue
                now = perf_counter()
                chunk = json.loads(line)
                if not isinstance(chunk, dict):
                    raise ValueError('Respuesta JSON invalida')
                if chunk.get('error'):
                    yield line + '\n'
                    return
                measurement.observe_chunk(chunk, now)
                yield line + '\n'
                if chunk.get('done') is True:
                    return
            raise ValueError('Streaming finalizado sin done:true')
    except (asyncio.CancelledError, GeneratorExit):
        if measurement.status != 'success':
            measurement.status = 'cancelled'
        raise
    except (httpx.HTTPError, ValueError):
        logger.exception('Error de inferencia: %s', measurement.request_id)
        yield json.dumps({'error': 'Error durante la inferencia'}) + '\n'
    finally:
        result = measurement.finish()
        # Shield protects the write against cancellation of the HTTP stream.
        task = asyncio.create_task(storage.save(result))
        try:
            await asyncio.shield(task)
        except asyncio.CancelledError:
            await task
            raise
