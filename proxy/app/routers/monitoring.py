from fastapi import APIRouter, Response
from prometheus_client import CONTENT_TYPE_LATEST, generate_latest

router = APIRouter()


@router.get('/metrics')
async def metrics():
    return Response(content=generate_latest(), headers={'Content-Type': CONTENT_TYPE_LATEST})
