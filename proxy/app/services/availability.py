import asyncio
import httpx
from app import config, metrics


async def check_availability(client: httpx.AsyncClient) -> None:
    while True:
        try:
            response = await client.get(f'{config.OLLAMA_URL}/api/tags', timeout=config.HEALTH_TIMEOUT)
            available = response.status_code == 200
        except httpx.HTTPError:
            available = False
        metrics.AVAILABILITY.set(int(available))
        metrics.HEALTH_CHECKS.labels(status='success' if available else 'error').inc()
        await asyncio.sleep(config.HEALTH_INTERVAL)
