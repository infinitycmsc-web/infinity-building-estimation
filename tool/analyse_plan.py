# -*- coding: utf-8 -*-
"""Run the whole chain in a work directory of its own and report what it made.

Every step reads and writes PLAN_DOCS (default docs/) and renders into PLAN_OUT
(default /downloads), so a run can be given a directory of its own and cannot
touch another run's files. This driver seeds that directory with the inputs the
app supplies, runs the steps in order, and writes manifest.json.

The numbers are exactly the numbers the tools already produce: this file only
decides what runs, in what order, and where the files land.

Inputs the run needs (any one missing is an error, never a default):
  plan_geometry.json, continuity_list.json, raft_columns.json,
  loads_design.json, column_bars_table.json
"""
import argparse, json, os, shutil, subprocess, sys, tempfile, time

TOOL = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOL)
REQUIRED = ['plan_geometry.json', 'continuity_list.json', 'raft_columns.json',
            'loads_design.json', 'column_bars_table.json']

class PlanError(RuntimeError):
    """A run that cannot start or a step that failed. The message says which."""


STEPS = [
    ('frame3d', ['frame3d.py'], {}),
    ('beam_depths', ['beam_schedule.py'], {}),
    ('frame3d_final', ['frame3d.py'], {}),
    ('beam_rebar', ['beam_rebar.py'], {}),
    ('flat_slab', ['flat_slab.py'], {}),
    ('flat_punching', ['flat_punching.py'], {}),
    ('frame3d_service', ['frame3d.py'], {'FRAME_SERVICE': '1', 'FRAME_OUT': 'frame3d_service.json'}),
    ('raft_loads', ['raft_loads.py'], {}),
    ('raft_ddm', ['raft_ddm.py'], {}),
    ('slab_design', ['slab_design.py'], {}),
    ('sheet_raft', ['draw_raft_rebar.py'], {}),
    ('sheet_columns', ['draw_column_sections.py'], {}),
    ('sheet_beam_schedule', ['draw_beam_schedule.py'], {}),
    ('sheet_beam_rebar', ['draw_beam_rebar.py'], {}),
    ('sheet_flat_slab', ['draw_flat_plan.py'], {}),
    ('sheet_slab_rebar', ['draw_slab_sheet.py'], {}),
]

SHEETS = ['raft_rebar.png', 'column_sections.png', 'beam_schedule.png',
          'beam_rebar.png', 'flat_slab_plan.png', 'slab_rebar.png']


def run(work, seed=None, verbose=False):
    os.makedirs(work, exist_ok=True)
    if seed:
        for f in os.listdir(seed):
            dst = os.path.join(work, f)
            if f.endswith('.json') and not os.path.exists(dst):
                shutil.copy2(os.path.join(seed, f), dst)
    missing = [f for f in REQUIRED if not os.path.exists(os.path.join(work, f))]
    if missing:
        raise PlanError('missing inputs: ' + ', '.join(missing))
    env0 = dict(os.environ, PLAN_DOCS=work, PLAN_OUT=work)
    log = []
    t0 = time.time()
    for name, cmd, extra in STEPS:
        env = dict(env0, **extra)
        t = time.time()
        p = subprocess.run([sys.executable, os.path.join(TOOL, cmd[0])], cwd=ROOT, env=env,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        log.append(dict(step=name, ok=(p.returncode == 0), seconds=round(time.time() - t, 1),
                        output=p.stdout.strip().splitlines()[-3:] if p.stdout else []))
        if p.returncode != 0:
            raise PlanError(f'{name} failed:\n{p.stdout}')
        if verbose:
            print(name, 'ok', log[-1]['seconds'], 's')
    man = dict(work=work, seconds=round(time.time() - t0, 1), steps=log,
               json=[f for f in sorted(os.listdir(work)) if f.endswith('.json')],
               sheets=[f for f in SHEETS if os.path.exists(os.path.join(work, f))],
               headlines=headlines(work))
    json.dump(man, open(os.path.join(work, 'manifest.json'), 'w'), indent=1)
    return man


def headlines(work):
    """The few numbers a reader checks first, taken from the files themselves."""
    def L(f):
        p = os.path.join(work, f)
        return json.load(open(p)) if os.path.exists(p) else None
    fr, sch, rdd, fs, sl = L('frame3d.json'), L('beam_schedule.json'), L('raft_ddm.json'), L('flat_slab.json'), L('slab_design.json')
    cols = L('raft_columns.json')
    out = {}
    if fr:
        out['frame'] = dict(applied=round(fr['equilibrium']['applied'], 1),
                            reactions=round(fr['equilibrium']['reactions'], 1),
                            outOfBalance=fr['equilibrium']['outOfBalance'],
                            columns=fr['model']['columns'], beams=fr['model']['beams'])
        over = [c for c in fr['columns'] if c['contour'] > 1.0]
        out['columns'] = dict(checked=len(fr['columns']), over=len(over),
                              worst=max(fr['columns'], key=lambda c: c['contour'])['mark'])
    if sch:
        out['beams'] = dict(rows=len(sch['rows']),
                            deepest=max(r['h'] for r in sch['rows']),
                            deflectionOver=sum(1 for r in sch['rows'] if r['spanOver']))
    if cols:
        out['raft'] = dict(service=cols['raft']['totalService'], pressure=cols['raft']['pressure'],
                           pMax=cols['raft']['pMax'], allowed=cols['raft']['qAllow'],
                           punchRatio=cols['raft'].get('punchRatio'))
    if rdd:
        out['raft']['marks'] = [[g['mark'], g['As']] for g in rdd.get('groups', [])]
    if fs:
        out['flat'] = dict(t=fs['T'], w=fs['W'], neg=fs['Mneg'], pos=fs['Mpos'])
    if sl:
        out['slabs'] = dict(panels=len(sl['panels']), types=len(sl['types']))
    return out


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--work', default=None, help='work directory (default: a fresh temp dir)')
    ap.add_argument('--seed', default=os.path.join(ROOT, 'docs'),
                    help='directory to seed missing inputs from (default: docs)')
    ap.add_argument('--no-seed', action='store_true', help='require every input in the work dir')
    a = ap.parse_args()
    work = a.work or tempfile.mkdtemp(prefix='plan-')
    man = run(work, None if a.no_seed else a.seed, verbose=True)
    print(json.dumps(man['headlines'], indent=1))
    print('work', work, 'in', man['seconds'], 's;', len(man['sheets']), 'sheets')
