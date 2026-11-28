from time import perf_counter
from fastapi import APIRouter, Depends, Request, Header, HTTPException
from fastapi.responses import StreamingResponse
import httpx
from app.dependencies import get_client
from app.schemas import InferenceRequest, ExperimentContext
from pydantic import ValidationError
from app.services.inference import generate_stream

router = APIRouter()


@router.post('/api/generate')
async def generate(payload: InferenceRequest, request: Request,
                   client: httpx.AsyncClient = Depends(get_client),
                   experiment_id: str | None = Header(default=None, alias="X-Experiment-ID"),
                   concurrent_users: int | None = Header(default=None, alias="X-Concurrent-Users"),
                   ollama_num_parallel: int | None = Header(default=None, alias="X-Ollama-Num-Parallel")):
    t0 = perf_counter()
    supplied = (experiment_id, concurrent_users, ollama_num_parallel)
    if any(value is not None for value in supplied) and not all(value is not None for value in supplied):
        raise HTTPException(422, "Se requieren las tres cabeceras experimentales")
    try:
        context = ExperimentContext(
            experiment_id=experiment_id if experiment_id is not None else "manual",
            concurrent_users=concurrent_users,
            ollama_num_parallel=ollama_num_parallel,
        )
    except ValidationError as exc:
        raise HTTPException(422, "Contexto experimental inválido") from exc
    return StreamingResponse(
        generate_stream(client, payload, t0, request.app.state.storage, context),
        media_type='application/x-ndjson',
    )
