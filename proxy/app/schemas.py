from typing import Literal
from pydantic import BaseModel, ConfigDict, model_validator
from app.config import EXPERIMENT_USERS, EXPERIMENT_PARALLEL


class InferenceRequest(BaseModel):
    model_config = ConfigDict(extra='forbid')
    prompt: str
    model: Literal['qwen2.5:1.5b'] = 'qwen2.5:1.5b'
    stream: Literal[True] = True


class ExperimentContext(BaseModel):
    model_config = ConfigDict(frozen=True)
    experiment_id: str
    concurrent_users: int | None = None
    ollama_num_parallel: int | None = None

    @model_validator(mode="after")
    def validate_combination(self):
        if self.experiment_id == "manual":
            if self.concurrent_users is not None or self.ollama_num_parallel is not None:
                raise ValueError("Manual no admite parámetros experimentales")
            return self
        if self.concurrent_users not in EXPERIMENT_USERS or self.ollama_num_parallel not in EXPERIMENT_PARALLEL:
            raise ValueError("Combinación experimental no permitida")
        index = EXPERIMENT_PARALLEL.index(self.ollama_num_parallel) * len(EXPERIMENT_USERS) + EXPERIMENT_USERS.index(self.concurrent_users) + 1
        if self.experiment_id != f"E{index:02d}":
            raise ValueError("experiment_id no coincide con la combinación")
        return self

    def metric_labels(self) -> dict[str, str]:
        return {
            "experiment_id": self.experiment_id,
            "concurrent_users": str(self.concurrent_users) if self.concurrent_users is not None else "unknown",
            "ollama_num_parallel": str(self.ollama_num_parallel) if self.ollama_num_parallel is not None else "unknown",
        }


class Measurement(ExperimentContext):
    request_id: str
    started_at: str
    timestamp: str
    model: str
    status: Literal['success', 'error', 'cancelled']
    ttft_seconds: float | None = None
    tpot_seconds: float | None = None
    duration_seconds: float
    generated_tokens: int | None = None
