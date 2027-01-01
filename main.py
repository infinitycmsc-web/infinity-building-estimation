import json
import sys
import tempfile
from pathlib import Path
from uuid import uuid4
import threading
import time

from fastapi import FastAPI, HTTPException, File, UploadFile
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / 'tool'))
try:                                     # the chain is only needed by /api/analyse-dxf
    import analyse_plan as plan_chain
except Exception:                        # keep the estimation API up if numpy is absent
    plan_chain = None

try:
    from .estimator import estimate
except ImportError:                      # run as a plain script, not as a package
    from estimator import estimate

app = FastAPI(title="INFINITY Building Estimation API", version="0.2.0")
PRICING_PATH = Path(__file__).with_name("pricing.json")

class EstimateRequest(BaseModel):
    floor_area: float = Field(gt=0, le=100000)
    floors: int = Field(gt=0, le=200)
    building_type: str = "سكني"
    finishing_level: str = "متوسط"
    governorate: str = "القاهرة"
    admin_percent: float = Field(default=5, ge=0, le=100)
    contingency_percent: float = Field(default=7, ge=0, le=100)

def load_pricing():
    return json.loads(PRICING_PATH.read_text(encoding="utf-8"))

@app.get("/health")
def lan_addresses():
    """Every IPv4 address this machine answers on, so the app can be pointed at one
    of them. A machine with Wi-Fi and Ethernet has more than one, and the wrong one
    is a silent failure, so all of them are printed rather than the first."""
    out = []
    try:
        import socket
        host = socket.gethostname()
        for info in socket.getaddrinfo(host, None, socket.AF_INET):
            ip = info[4][0]
            if ip not in out and not ip.startswith('127.'):
                out.append(ip)
    except Exception:
        pass
    if not out:                                  # fall back to the route to the internet
        try:
            import socket
            sk = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            sk.connect(('8.8.8.8', 80))
            out.append(sk.getsockname()[0])
            sk.close()
        except Exception:
            pass
    return out


def health():
    return {"status": "ok", "version": "0.2.0"}

@app.get("/api/prices")
def prices():
    return load_pricing()

@app.post("/api/estimate")
def create_estimate(request: EstimateRequest):
    try:
        return estimate(request.model_dump(), load_pricing())
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))


# ---------------------------------------------------------------- the plan chain
# The analysis that produces the sheets is the chain in tool/, run in a directory
# of its own per request. This endpoint takes the five inputs that describe the
# building, runs the chain, and returns what it made. It does not design anything
# itself and it does not fall back to the fixture: a missing input is an error,
# because a plausible sheet for the wrong building is worse than no sheet.
RUNS = Path(tempfile.gettempdir()) / 'infinity-runs'
INPUTS = [('plan_geometry', 'plan_geometry.json'),
          ('continuity_list', 'continuity_list.json'),
          ('raft_columns', 'raft_columns.json'),
          ('loads_design', 'loads_design.json'),
          ('column_bars_table', 'column_bars_table.json')]


@app.post("/api/analyse-dxf")
async def analyse_dxf(
        plan_geometry: UploadFile = File(...),
        continuity_list: UploadFile = File(...),
        raft_columns: UploadFile = File(...),
        loads_design: UploadFile = File(...),
        column_bars_table: UploadFile = File(...)):
    if plan_chain is None:
        raise HTTPException(503, "the analysis chain is not available on this server")
    uploads = dict(plan_geometry=plan_geometry, continuity_list=continuity_list,
                   raft_columns=raft_columns, loads_design=loads_design,
                   column_bars_table=column_bars_table)
    run_id = uuid4().hex
    work = RUNS / run_id
    work.mkdir(parents=True, exist_ok=True)
    for field, name in INPUTS:
        data = await uploads[field].read()
        try:
            json.loads(data)
        except Exception:
            raise HTTPException(400, f"{name} is not JSON")
        (work / name).write_bytes(data)
    try:
        man = plan_chain.run(str(work), seed=None)
    except plan_chain.PlanError as exc:
        raise HTTPException(400, str(exc))
    return dict(run_id=run_id, seconds=man['seconds'], headlines=man['headlines'],
                sheets=man['sheets'], steps=man['steps'],
                sheet_urls={s: f"/api/analyse-dxf/{run_id}/{s}" for s in man['sheets']})


# The chain takes about 90 seconds on one core, and a free host gives a tenth of
# a core, so the work cannot live inside the HTTP request: it runs as a job the
# app starts and then asks about. Nothing about the analysis changes - the same
# plan_chain.run, in the same work directory, with the same manifest.
JOBS = {}


def _run_job(run_id, work):
    job = JOBS[run_id]
    try:
        man = plan_chain.run(str(work), seed=None)
        job.update(state='done', seconds=man['seconds'], headlines=man['headlines'],
                   sheets=man['sheets'], steps=man['steps'],
                   sheet_urls={s: f"/api/analyse-dxf/{run_id}/{s}" for s in man['sheets']})
    except plan_chain.PlanError as exc:
        job.update(state='failed', error=str(exc))
    except Exception as exc:                       # never leave a job spinning for ever
        job.update(state='failed', error=f'{type(exc).__name__}: {exc}')
    finally:
        job['finished'] = time.time()


@app.post("/api/analyse-dxf/start")
async def analyse_dxf_start(
        plan_geometry: UploadFile = File(...),
        continuity_list: UploadFile = File(...),
        raft_columns: UploadFile = File(...),
        loads_design: UploadFile = File(...),
        column_bars_table: UploadFile = File(...)):
    """Accept the five inputs, start the chain in the background, answer at once."""
    if plan_chain is None:
        raise HTTPException(503, "the analysis chain is not available on this server")
    uploads = dict(plan_geometry=plan_geometry, continuity_list=continuity_list,
                   raft_columns=raft_columns, loads_design=loads_design,
                   column_bars_table=column_bars_table)
    run_id = uuid4().hex
    work = RUNS / run_id
    work.mkdir(parents=True, exist_ok=True)
    for field, name in INPUTS:
        data = await uploads[field].read()
        try:
            json.loads(data)
        except Exception:
            raise HTTPException(400, f"{name} is not JSON")
        (work / name).write_bytes(data)
    JOBS[run_id] = dict(state='running', started=time.time(), work=str(work))
    threading.Thread(target=_run_job, args=(run_id, work), daemon=True).start()
    return dict(run_id=run_id, state='running',
                status_url=f"/api/analyse-dxf/{run_id}/status")


@app.get("/api/analyse-dxf/{run_id}/status")
def analyse_dxf_status(run_id: str):
    """What the app polls: the state, how long it has been running, and on success
    the sheets it can fetch. On failure the reason, in the chain's own words."""
    job = JOBS.get(run_id)
    if job is None:
        man = RUNS / run_id / 'manifest.json'
        if man.exists():                       # a run from before a restart
            m = json.loads(man.read_text())
            return dict(run_id=run_id, state='done', seconds=m['seconds'],
                        headlines=m['headlines'], sheets=m['sheets'],
                        sheet_urls={s: f"/api/analyse-dxf/{run_id}/{s}" for s in m['sheets']})
        raise HTTPException(404, "no such run")
    out = dict(run_id=run_id, state=job['state'],
               elapsed=round((job.get('finished') or time.time()) - job['started'], 1))
    for k in ('seconds', 'headlines', 'sheets', 'sheet_urls', 'steps', 'error'):
        if k in job:
            out[k] = job[k]
    return out


@app.get("/api/analyse-dxf/{run_id}/{name}")
def analyse_sheet(run_id: str, name: str):
    work = RUNS / run_id
    man = work / 'manifest.json'
    if not man.exists():
        raise HTTPException(404, "no such run")
    if name not in json.loads(man.read_text())['sheets']:
        raise HTTPException(404, "no such sheet in this run")
    return FileResponse(work / name, media_type='image/png')


def _banner(port):
    print('=' * 62)
    print('INFINITY analysis server')
    print('  on this machine : http://127.0.0.1:%d/health' % port)
    for ip in lan_addresses():
        print('  from the phone  : http://%s:%d   <-- type this in the app' % (ip, port))
    if not lan_addresses():
        print('  no network address found: connect the machine to the office network')
    print('  the phone and this machine must be on the same network')
    print('=' * 62)


if __name__ == '__main__':
    import os
    import uvicorn
    port = int(os.environ.get('PORT', '8000'))
    _banner(port)
    uvicorn.run(app, host='0.0.0.0', port=port)
