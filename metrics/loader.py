"""Lectura y validación de los resultados de una ejecución."""
import json
from pathlib import Path


def load_run(path: Path, selected: str | None = None):
    scenarios = sorted(p for p in path.glob('E[0-9][0-9]') if p.is_dir())
    if selected:
        scenarios = [p for p in scenarios if p.name == selected]
    if not scenarios:
        raise ValueError(f'No se encontraron escenarios en {path}')
    if not selected and [p.name for p in scenarios] != [f'E{i:02d}' for i in range(1, 19)]:
        raise ValueError('Se esperaban E01–E18; use --experiment para un escenario individual')
    run_ids, request_ids = set(), set()
    for folder in scenarios:
        meta = json.loads((folder / 'metadata.json').read_text())
        rows = [json.loads(line) for line in (folder / 'measurements.jsonl').read_text().splitlines() if line.strip()]
        run_ids.add(meta['run_id'])
        if len(run_ids) != 1 or meta['experiment_id'] != folder.name or meta['locust_exit_code'] != 0 or not rows:
            raise ValueError(f'Metadatos o ejecución inválidos: {folder}')
        for row in rows:
            for key in ('experiment_id', 'concurrent_users', 'ollama_num_parallel'):
                if row[key] != meta[key]:
                    raise ValueError(f'Etiqueta incorrecta: {folder}, {key}')
            if row['request_id'] in request_ids:
                raise ValueError(f'Solicitud duplicada: {row["request_id"]}')
            request_ids.add(row['request_id'])
            if row['status'] not in ('success', 'error', 'cancelled'):
                raise ValueError(f'Estado desconocido: {row["status"]}')
        yield meta, rows
