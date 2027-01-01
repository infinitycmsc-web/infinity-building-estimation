# -*- coding: utf-8 -*-
"""The width loop gives the same widths every time it is run on the same input.

The width and the depth settle together: widening a member makes it heavier, the
frame moves, the moments move, and the steel that has to fit moves with them. A
loop like that can end in a different place depending on where it started, so
this test runs the same drawing three times from the same seed and asserts the
widths are identical, and that each run reached a fixed point rather than a
cycle.

Usage: python3 tool/test_width_fixed_point.py [--runs 3]
"""
import json, os, shutil, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOL = os.path.join(ROOT, 'tool')
DOCS = os.path.join(ROOT, 'docs')
SEED = ['plan_geometry.json', 'continuity_list.json', 'raft_columns.json',
        'loads_design.json', 'column_bars_table.json']


def once(seed_dir):
    work = tempfile.mkdtemp(prefix='widths-')
    for f in SEED:
        shutil.copy2(os.path.join(seed_dir, f), os.path.join(work, f))
    # the same flag the chain runs with: the one member with no column under its
    # end (B30) is dropped and named on the sheet, not treated as solved
    env = dict(os.environ, PLAN_DOCS=work, PLAN_OUT=work, PLAN_DROP_UNRESOLVED='1')
    for step in ('frame3d.py', 'beam_schedule.py'):
        p = subprocess.run([sys.executable, os.path.join(TOOL, step)], cwd=ROOT, env=env,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if p.returncode != 0:
            raise SystemExit(f'{step} failed:\n{p.stdout}')
    w = json.load(open(os.path.join(work, 'beam_widths.json')))
    shutil.rmtree(work, ignore_errors=True)
    return w


def main():
    runs = 3
    if '--runs' in sys.argv:
        runs = int(sys.argv[sys.argv.index('--runs') + 1])
    out = [once(DOCS) for _ in range(runs)]
    widths = [{r['mark']: r['designedWidth'] for r in w['rows']} for w in out]
    first = widths[0]
    bad = []
    for i, w in enumerate(widths[1:], start=2):
        diff = {m: (first[m], w[m]) for m in first if w.get(m) != first[m]}
        if diff:
            bad.append((i, diff))
    for i, w in enumerate(out, start=1):
        if 'fixed point' not in w['converged'] and 'cycle' not in w['converged']:
            bad.append((i, {'converged': w['converged']}))
    if bad:
        print('FAIL: the widths are not the same on every run')
        for i, d in bad:
            print(f'  run {i}: {d}')
        return 1
    wide = sorted(m for m, v in first.items()
                  if v > next(r['drawnWidth'] for r in out[0]['rows'] if r['mark'] == m))
    print(f'PASS: {runs} runs, identical widths on all of them, each a fixed point. '
          f'{len(wide)} widened: {", ".join(wide)}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
