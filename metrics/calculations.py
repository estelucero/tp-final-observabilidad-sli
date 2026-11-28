"""Percentiles empíricos y estadísticas por escenario."""
import numpy as np


def samples(rows, field, scale=1):
    values = []
    for row in rows:
        if row['status'] != 'success' or row[field] is None:
            continue
        value = float(row[field]) * scale
        if not np.isfinite(value) or value < 0:
            raise ValueError(f'Medición inválida: {row["request_id"]}, {field}')
        values.append(value)
    return np.array(values, dtype=float)


def percentiles(values):
    if not len(values):
        return None, None
    return tuple(float(v) for v in np.percentile(values, [50, 95], method='linear'))


def summarize(meta, rows):
    ttft = samples(rows, 'ttft_seconds')
    tpot = samples(rows, 'tpot_seconds', 1000)
    duration = samples(rows, 'duration_seconds')
    d50, d95 = percentiles(duration)
    p50, p95 = percentiles(ttft)
    q50, q95 = percentiles(tpot)
    success = sum(r['status'] == 'success' for r in rows)
    errors = sum(r['status'] == 'error' for r in rows)
    cancelled = sum(r['status'] == 'cancelled' for r in rows)
    return dict(experiment_id=meta['experiment_id'], run_id=meta['run_id'],
                parallel=meta['ollama_num_parallel'], users=meta['concurrent_users'],
                started_at=meta['started_at'], locust_exited_at=meta['locust_exited_at'],
                load_duration=meta['load_duration'], total=len(rows), success=success,
                errors=errors, cancelled=cancelled,
                error_rate_pct=100*errors/(success+errors) if success+errors else None,
                ttft_n=len(ttft), ttft_p50_s=p50, ttft_p95_s=p95,
                tpot_n=len(tpot), tpot_p50_ms=q50, tpot_p95_ms=q95,
                duration_n=len(duration), duration_p50_s=d50, duration_p95_s=d95,
                slo_met=p95 < 2 if p95 is not None else None,
                generated_tokens=sum(r.get('generated_tokens') or 0 for r in rows if r['status']=='success'))
