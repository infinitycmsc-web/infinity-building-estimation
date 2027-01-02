"""Run the analysis chain a step at a time, resuming where the last command left
off. The chain is the same tool/analyse_plan.py loop - same steps, same order,
same environment - split so a slow box can finish it across several commands
instead of being cut off in the middle.
"""
import json
import os
import subprocess
import sys
import time

ROOT = '/workspace/repo'
sys.path.insert(0, os.path.join(ROOT, 'tool'))
import analyse_plan as chain

work = sys.argv[1] if len(sys.argv) > 1 else '/tmp/work1'
budget = float(sys.argv[2]) if len(sys.argv) > 2 else 95.0
state_path = os.path.join(work, '.step_idx')
idx = int(open(state_path).read().strip()) if os.path.exists(state_path) else 0

env0 = dict(os.environ, PLAN_DOCS=work, PLAN_OUT=work)
t0 = time.time()
steps = chain.STEPS
while idx < len(steps):
    name, cmd, extra = steps[idx]
    if time.time() - t0 > budget:
        break
    env = dict(env0, **extra)
    t = time.time()
    p = subprocess.run([sys.executable, os.path.join(chain.TOOL, cmd[0])], cwd=ROOT,
                       env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    ok = p.returncode == 0
    print('STEP %-22s %-5s %5.1fs %s' % (name, 'ok' if ok else 'FAIL', time.time() - t,
                                         (p.stdout or '').strip().splitlines()[-1:] or ''))
    if not ok:
        print((p.stdout or '')[-1500:])
        sys.exit(1)
    idx += 1
    open(state_path, 'w').write(str(idx))

if idx >= len(steps):
    man = dict(work=work, seconds=round(time.time() - t0, 1),
               json=[f for f in sorted(os.listdir(work)) if f.endswith('.json')],
               sheets=[f for f in chain.SHEETS if os.path.exists(os.path.join(work, f))],
               headlines=chain.headlines(work))
    json.dump(man, open(os.path.join(work, 'manifest.json'), 'w'), indent=1)
    print('DONE sheets=%d %s' % (len(man['sheets']), man['sheets']))
    print('HEADLINES', json.dumps(man['headlines'], ensure_ascii=False)[:700])
else:
    print('PROGRESS %d/%d steps' % (idx, len(steps)))
