# -*- coding: utf-8 -*-
"""The beam depths must not depend on how many times the tool has been run.

Run:  python3 tool/test_convergence.py     (about 90 seconds; needs docs/ inputs)

Three consecutive runs on the same input must give the same depths. Two matching
runs alone would not prove much - a two-cycle would also repeat itself - so this
checks the third as well, and checks that each run reports a fixed point rather
than a cycle it broke by taking the deeper set.
"""
import json, os, shutil, subprocess, sys, tempfile

TOOL = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOL)
INPUTS = ['plan_geometry.json', 'continuity_list.json', 'raft_columns.json',
          'loads_design.json', 'column_bars_table.json', 'beam_depths.json']


def run(work, script, **env):
    e = dict(os.environ, PLAN_DOCS=work, PLAN_OUT=work, **env)
    p = subprocess.run([sys.executable, os.path.join(TOOL, script)], cwd=ROOT, env=e,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    assert p.returncode == 0, p.stdout
    return p.stdout


def test_depths_reach_a_fixed_point():
    work = tempfile.mkdtemp(prefix='conv-')
    for f in INPUTS:
        src = os.path.join(ROOT, 'docs', f)
        if os.path.exists(src):
            shutil.copy2(src, os.path.join(work, f))
    run(work, 'frame3d.py')
    seen = []
    for _ in range(3):
        run(work, 'beam_schedule.py')
        d = json.load(open(os.path.join(work, 'beam_depths.json')))
        seen.append(dict(d))
        sch = json.load(open(os.path.join(work, 'beam_schedule.json')))
        assert sch['converged'] == 'fixed point', f"run did not settle: {sch['converged']}"
        worst = max(r['K'] for r in sch['rows'])
        assert worst <= 0.156, f'a section is over the singly reinforced limit: K {worst}'
    assert seen[0] == seen[1], 'the same input gave different depths on the second run'
    assert seen[1] == seen[2], 'the same input gave different depths on the third run'
    assert len(seen[0]) >= 40, f'only {len(seen[0])} beams came out'
    print(f'fixed point after three runs: {len(seen[0])} beams, '
          f'{sum(1 for m in seen[0] if seen[0][m] != seen[1].get(m))} moved between runs')
    return seen[0]


if __name__ == '__main__':
    d = test_depths_reach_a_fixed_point()
    print('PASS', {m: int(v * 1000) for m, v in sorted(d.items())})
