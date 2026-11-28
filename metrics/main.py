"""Consolida los 18 escenarios y genera cinco gráficos comparativos."""
import argparse
import csv
from pathlib import Path
from loader import load_run
from calculations import summarize
from plots import generate_plots, USERS, PARALLEL


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run', required=True, type=Path)
    parser.add_argument('--output', type=Path, default=Path(__file__).parent / 'results')
    args = parser.parse_args()
    summary = [summarize(meta, rows) for meta, rows in load_run(args.run)]
    expected = [(p,u) for p in PARALLEL for u in USERS]
    actual = [(r['parallel'],r['users']) for r in summary]
    if actual != expected:
        raise ValueError(f'Matriz experimental inesperada: {actual}')
    out = args.output / summary[0]['run_id'] / 'general'
    out.mkdir(parents=True, exist_ok=True)
    with (out / 'results.csv').open('w', newline='', encoding='utf-8') as file:
        writer = csv.DictWriter(file, fieldnames=list(summary[0]))
        writer.writeheader()
        writer.writerows(summary)
    generate_plots(summary, out)
    print(f'{len(summary)} escenarios procesados. Resultados: {out}')


if __name__ == '__main__':
    main()
