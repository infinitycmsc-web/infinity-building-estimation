# -*- coding: utf-8 -*-
"""Set B, sheet B1: the right block's 0s20 region as a flat plate, designed by
the equivalent-frame route (the same route as A25).

Nothing here comes from a frame model: this block is not in docs/frame3d.json and
its columns are not in docs/raft_columns.json, so there are no column marks and no
column loads. The design uses what the drawing does give - the plate outline, the
column outlines, the spans - and the slab load w, exactly as a hand design would.

Reads the DXF directly, because docs/plan_geometry.json only holds the left block.
"""
import glob, json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ezdxf
from flat_slab import stripMoment, W, T, D_TOP
import a25_design as DS

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, 'docs')


def in_poly(x, y, p):
    ins, n = False, len(p)
    for i in range(n):
        a, b = p[i], p[(i + 1) % n]
        if (a[1] > y) != (b[1] > y):
            if x < a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1]):
                ins = not ins
    return ins


def area_of(p):
    s = 0.0
    for i in range(len(p)):
        a, b = p[i], p[(i + 1) % len(p)]
        s += a[0] * b[1] - b[0] * a[1]
    return abs(s) / 2.0


def load():
    f = sorted(glob.glob('/workspace/fixtures/*.dxf'))[0]
    msp = ezdxf.readfile(f).modelspace()
    plate = None
    for e in msp:
        if e.dxf.layer == '0s20' and e.dxftype() == 'LWPOLYLINE':
            pts = [(p[0], p[1]) for p in e.get_points()]
            if min(p[0] for p in pts) > 45:
                plate = pts
    cols = []
    for e in msp:
        if e.dxf.layer == '0cols' and e.dxftype() == 'LWPOLYLINE':
            pts = [(p[0], p[1]) for p in e.get_points()]
            xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
            cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
            if in_poly(cx, cy, plate):
                cols.append(dict(cx=cx, cy=cy, w=max(xs) - min(xs), h=max(ys) - min(ys)))
    voids = []
    for e in msp:
        if e.dxf.layer == '0voids' and e.dxftype() == 'LWPOLYLINE':
            pts = [(p[0], p[1]) for p in e.get_points()]
            xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
            cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
            if in_poly(cx, cy, plate):
                voids.append(dict(pts=pts, area=area_of(pts)))
    return plate, cols, voids


def cluster(vals, tol=0.55):
    out = []
    for v in sorted(vals):
        if out and abs(v - out[-1][-1]) <= tol:
            out[-1].append(v)
        else:
            out.append([v])
    return [sum(g) / len(g) for g in out]


def design():
    plate, cols, voids = load()
    res = dict(plate=plate, cols=cols, voids=voids,
               gross=area_of(plate), void_area=sum(v['area'] for v in voids))
    res['net'] = res['gross'] - res['void_area']
    lines = []
    for axis in ('x', 'y'):
        key = 'cx' if axis == 'x' else 'cy'
        other = 'cy' if axis == 'x' else 'cx'
        for v in cluster([c[key] for c in cols]):
            mem = [c for c in cols if abs(c[key] - v) <= 0.55]
            sup = sorted(c[other] for c in mem)
            uniq = []
            for s in sup:
                if not uniq or abs(s - uniq[-1]) > 0.55:
                    uniq.append(s)
            if len(uniq) < 2:
                continue
            st = stripMoment(uniq)
            if not st:
                continue
            Lmax = max(s['L'] for s in st)
            if Lmax > 6.0:
                continue
            lines.append(dict(axis=axis, at=v, L=Lmax, spans=[s['L'] for s in st], n=len(uniq)))
    for r in lines:
        r['M0'] = W * r['L'] ** 2 / 8.0
        r['Mn'] = DS.NEG * r['M0']
        r['Mp'] = DS.POS * r['M0']
        r['Mnc'] = r['Mn'] * 2 * DS.SH_NEG_COL
        r['Mpc'] = r['Mp'] * 2 * DS.SH_POS_COL
        r['as_nc'] = DS.as_for(r['Mnc'])[0]
        r['as_pc'] = DS.as_for(r['Mpc'])[0]
    gn = max(lines, key=lambda r: r['as_nc'])
    gp = max(lines, key=lambda r: r['as_pc'])
    res.update(lines=lines, gn=gn, gp=gp,
               top=DS.pick(gn['as_nc']), bot=DS.pick(gp['as_pc']))
    h = 0.10
    xs = [p[0] for p in plate]; ys = [p[1] for p in plate]
    trib = [0.0] * len(cols)
    yy = min(ys) + h / 2
    while yy < max(ys):
        xx = min(xs) + h / 2
        while xx < max(xs):
            if in_poly(xx, yy, plate) and not any(in_poly(xx, yy, v['pts']) for v in voids):
                j = min(range(len(cols)), key=lambda i: (cols[i]['cx'] - xx) ** 2 + (cols[i]['cy'] - yy) ** 2)
                trib[j] += h * h
            xx += h
        yy += h
    rows = []
    for c, a in zip(cols, trib):
        b = round(c['w'] * 1000 / 50.0) * 50.0
        t = round(c['h'] * 1000 / 50.0) * 50.0
        u = 2 * ((b + D_TOP) + (t + D_TOP))
        cap = 0.653 * u * D_TOP / 1000.0
        N = a * W
        rows.append(dict(cx=c['cx'], cy=c['cy'], b=b, t=t, u=u, area=a, N=N, cap=cap, ratio=N / cap))
    rows.sort(key=lambda r: -r['ratio'])
    res['punch'] = rows
    return res


if __name__ == '__main__':
    r = design()
    print('plate %.2f x %.2f  gross %.1f  voids %d %.1f  net %.1f' % (
        max(p[0] for p in r['plate']) - min(p[0] for p in r['plate']),
        max(p[1] for p in r['plate']) - min(p[1] for p in r['plate']),
        r['gross'], len(r['voids']), r['void_area'], r['net']))
    print('cols %d' % len(r['cols']))
    for ln in sorted(r['lines'], key=lambda x: (x['axis'], -x['as_nc'])):
        print('  %s at %6.2f  n%d L %.2f  M0 %5.2f  neg %.2f x1.5 %.2f As %3.0f | pos As %3.0f'
              % (ln['axis'], ln['at'], ln['n'], ln['L'], ln['M0'], ln['Mn'], ln['Mnc'], ln['as_nc'], ln['as_pc']))
    print('governing neg %.0f top %s | pos %.0f bot %s' % (r['gn']['as_nc'], r['top'], r['gp']['as_pc'], r['bot']))
    for p in r['punch'][:6]:
        print('  punch %.2f,%6.2f %4.0fx%4.0f N %6.1f cap %6.1f ratio %.2f'
              % (p['cx'], p['cy'], p['b'], p['t'], p['N'], p['cap'], p['ratio']))
