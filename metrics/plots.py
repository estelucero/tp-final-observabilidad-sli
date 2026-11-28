"""Comparaciones generales entre configuraciones experimentales."""
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np

USERS = [1, 2, 4, 8, 12, 16]
PARALLEL = [1, 2, 4]


def comparative(summary, field, label, unit, path, slo=None):
    fig, ax = plt.subplots(figsize=(9, 5))
    for parallel, marker in zip(PARALLEL, ['o', 's', '^']):
        by_user = {r['users']: r[field] for r in summary if r['parallel'] == parallel}
        values = [by_user.get(u) if by_user.get(u) is not None else np.nan for u in USERS]
        ax.plot(USERS, values, marker=marker, linewidth=2, label=f'Paralelismo {parallel}')
    if slo is not None:
        ax.axhline(slo, linestyle='--', color='firebrick', label=f'Umbral SLO: {slo:g} s')
    ax.set(title=f'{label} según concurrencia y paralelismo', xlabel='Usuarios concurrentes', ylabel=f'{label} ({unit})', xticks=USERS, ylim=(0, None))
    ax.grid(alpha=.25)
    ax.legend()
    fig.tight_layout()
    fig.savefig(path, dpi=300, bbox_inches='tight')
    plt.close(fig)


def generate_plots(summary, out):
    for field, label, unit, slo in [
        ('ttft_p50_s', 'TTFT p50', 's', None),
        ('ttft_p95_s', 'TTFT p95', 's', 2),
        ('tpot_p50_ms', 'TPOT p50', 'ms/token', None),
        ('tpot_p95_ms', 'TPOT p95', 'ms/token', None),
        ('duration_p95_s', 'Latencia total p95', 's', None),
    ]:
        comparative(summary, field, label, unit, out / f'{field}.png', slo)
