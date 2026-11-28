import asyncio
from contextlib import asynccontextmanager, suppress
import httpx
from fastapi import FastAPI
from app import config
from app.routers import inference, monitoring
from app.services.availability import check_availability
from app.services.storage import MeasurementStorage


@asynccontextmanager
async def lifespan(app: FastAPI):
    timeout = httpx.Timeout(connect=5, read=config.READ_TIMEOUT, write=10, pool=10)
    limits = httpx.Limits(max_connections=50, max_keepalive_connections=20)
    async with httpx.AsyncClient(timeout=timeout, limits=limits, trust_env=False) as client:
        app.state.client = client
        app.state.storage = MeasurementStorage()
        health_task = asyncio.create_task(check_availability(client))
        try:
            yield
        finally:
            health_task.cancel()
            with suppress(asyncio.CancelledError):
                await health_task


app = FastAPI(title='Ollama Instrumentation Proxy', lifespan=lifespan)
app.include_router(inference.router)
app.include_router(monitoring.router)
