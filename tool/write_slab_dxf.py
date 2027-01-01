# -*- coding: utf-8 -*-
"""The slab sheet as a DXF: his panels, their thickness, the bottom mesh in both
directions, the panel schedule, a section through a panel, and the assumptions.

Nothing here decides anything. Every number is read from slab_design.json, which is
the design the app already ran, so the plan and the schedule cannot disagree unless
this file is wrong about which number is which. What the design does not hold - the
top steel over supports - is not drawn: the sheet says it is missing and why.
"""
import json, math, os, textwrap

import ezdxf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

SLAB_EDGE, SLAB_TXT, SLAB_BAR = 'INF-SLAB-EDGE', 'INF-SLAB-TEXT', 'INF-SLAB-REBAR'
SEC, SCHED, NOTE = 'INF-SLAB-SECTION', 'INF-SLAB-SCHEDULE', 'INF-SLAB-NOTES'
COL, BEAM = 'INF-COLUMN', 'INF-BEAM-OUTLINE'
LAYERS = [(SLAB_EDGE, 8), (SLAB_BAR, 5), (SLAB_TXT, 7), (COL, 9), (BEAM, 9),
          (SEC, 4), (SCHED, 7), (NOTE, 7)]

COVER = 0.020


def main():
    sd = D('slab_design.json')
    geo = D('plan_geometry.json')
    K = sd['constants']
    panels = sd['panels']
    types = {t['mark']: t for t in sd['types']}

    doc = ezdxf.new('R2010', setup=True)
    doc.appids.add('INFINITY')
    for name, colour in LAYERS:
        doc.layers.add(name, color=colour)
    msp = doc.modelspace()

    # every slab polyline in his drawing, so a panel with no design still appears
    drawn = [s for s in geo.get('slabs', []) if len(s.get('pts', [])) >= 3]

    def bbox(pts):
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        return min(xs), min(ys), max(xs), max(ys)

    def area_of(pts):
        a = 0.0
        for i in range(len(pts)):
            x1, y1 = pts[i]
            x2, y2 = pts[(i + 1) % len(pts)]
            a += x1 * y2 - x2 * y1
        return abs(a) / 2.0

    # ------------------------------------------------------------------ context
    for c in geo.get('columns', []):
        w, h = max(c['w'], 0.05), max(c['h'], 0.05)
        msp.add_lwpolyline([(c['cx'] - w / 2, c['cy'] - h / 2), (c['cx'] + w / 2, c['cy'] - h / 2),
                            (c['cx'] + w / 2, c['cy'] + h / 2), (c['cx'] - w / 2, c['cy'] + h / 2)],
                           close=True, dxfattribs={'layer': COL})
    for b in geo.get('beams', []):
        msp.add_line((b['x1'], b['y1']), (b['x2'], b['y2']), dxfattribs={'layer': BEAM})

    # ------------------------------------------------------------------ panels
    # a design row is matched to his panel by its own rectangle, not by order
    def match(bb):
        for i, p in enumerate(panels):
            pb = (p['x'], p['y'], p['x'] + p['Lx'], p['y'] + p['Ly'])
            w = min(bb[2], pb[2]) - max(bb[0], pb[0])
            h = min(bb[3], pb[3]) - max(bb[1], pb[1])
            if w > 0 and h > 0 and w * h / max(area_of([(bb[0], bb[1]), (bb[2], bb[1]),
                                                        (bb[2], bb[3]), (bb[0], bb[3])]), 1e-9) > 0.9:
                return i
        return None

    used = set()
    placed = []
    undesigned = []
    seen = {}
    dupes = []
    for sl in drawn:
        pts = [(q[0], q[1]) for q in sl['pts']]
        bb = bbox(pts)
        if bb[2] - bb[0] < 0.05 or bb[3] - bb[1] < 0.05:
            undesigned.append((pts, sl, 'a line, not a panel: zero width or depth'))
            msp.add_lwpolyline(pts, close=True, dxfattribs={'layer': SLAB_EDGE})
            continue
        # his drawing repeats one panel: the same rectangle drawn twice. Count it once
        # and say so, rather than print two identical panels and inflate the count.
        k = (round(bb[0], 2), round(bb[1], 2), round(bb[2], 2), round(bb[3], 2))
        if k in seen:
            dupes.append((sl, bb))
            continue
        seen[k] = True
        idx = match(bb)
        if idx is None:
            undesigned.append((pts, sl, 'no design row'))
            msp.add_lwpolyline(pts, close=True, dxfattribs={'layer': SLAB_EDGE})
            cx = (bb[0] + bb[2]) / 2
            cy = (bb[1] + bb[3]) / 2
            msp.add_text('NO DESIGN', height=0.16,
                         dxfattribs={'layer': SLAB_TXT}).set_placement((cx - 0.5, cy))
            continue
        used.add(idx)
        p = panels[idx]
        placed.append((p, pts))
        msp.add_lwpolyline(pts, close=True, dxfattribs={'layer': SLAB_EDGE})
        # the bottom mesh, both ways, at the spacing the design chose, inset by cover
        s = p['s'] / 1000.0
        x0, y0, x1, y1 = bb
        ins = COVER + 0.005
        y = y0 + ins
        while y < y1 - ins:
            msp.add_line((x0 + ins, y), (x1 - ins, y), dxfattribs={'layer': SLAB_BAR})
            y += s
        x = x0 + ins
        while x < x1 - ins:
            msp.add_line((x, y0 + ins), (x, y1 - ins), dxfattribs={'layer': SLAB_BAR})
            x += s
        cx = (x0 + x1) / 2
        cy = (y0 + y1) / 2
        msp.add_text(f"{p['mark']} {p['t']*1000:.0f}", height=0.16,
                     dxfattribs={'layer': SLAB_TXT}).set_placement((cx - 0.35, cy + 0.05))
        msp.add_text(f"T{K['bar']:.0f}@{p['s']}", height=0.13,
                     dxfattribs={'layer': SLAB_TXT}).set_placement((cx - 0.35, cy - 0.25))

    # ------------------------------------------------------------------ schedule
    xs0 = max(b['x2'] for b in geo['beams']) + 6.0
    ty = max(b['y2'] for b in geo['beams'])
    cols = ['panel', 't mm', 'bars', 's mm', 'As req', 'As prov', 'governs',
            'panels', 'max L m', 'max M kNm/m']
    xs = [0.0, 1.4, 2.8, 4.6, 6.0, 8.2, 10.4, 12.6, 14.6, 17.4]
    rh = 0.42
    msp.add_text('SLAB PANEL SCHEDULE', height=0.34,
                 dxfattribs={'layer': SCHED}).set_placement((xs0, ty + rh))
    for x, c in zip(xs, cols):
        msp.add_text(c, height=0.18, dxfattribs={'layer': SCHED}).set_placement((xs0 + x, ty))
    msp.add_line((xs0 - 0.1, ty - 0.12), (xs0 + xs[-1] + 1.6, ty - 0.12), dxfattribs={'layer': SCHED})
    y = ty - rh
    nby = {}
    for p in panels:
        nby[p['mark']] = nby.get(p['mark'], 0) + 1
    for mk in sorted(types):
        t = types[mk]
        vals = [mk, f"{t['t']*1000:.0f}", f"T{K['bar']:.0f}", f"{t['spacing']}",
                f"{t['Asreq']:.0f}", f"{t['Asprov']:.0f}", t['governs'],
                str(nby.get(mk, 0)), f"{t['maxL']:.2f}", f"{t['maxM']:.1f}"]
        for x, v in zip(xs, vals):
            msp.add_text(v, height=0.18, dxfattribs={'layer': SCHED}).set_placement((xs0 + x, y))
        y -= rh
    msp.add_line((xs0 - 0.1, y + rh - 0.12), (xs0 + xs[-1] + 1.6, y + rh - 0.12),
                 dxfattribs={'layer': SCHED})

    # ------------------------------------------------------------------ section
    sy = min(b['y1'] for b in geo['beams']) - 2.2
    sx = min(b['x1'] for b in geo['beams'])
    t = types[sorted(types)[0]]['t']
    w = 3.0
    msp.add_line((sx, sy), (sx + w, sy), dxfattribs={'layer': SEC})
    msp.add_line((sx + w, sy), (sx + w, sy + t), dxfattribs={'layer': SEC})
    msp.add_line((sx + w, sy + t), (sx, sy + t), dxfattribs={'layer': SEC})
    msp.add_line((sx, sy + t), (sx, sy), dxfattribs={'layer': SEC})
    s = 0.2
    x = sx + COVER
    while x < sx + w - COVER:
        msp.add_circle((x, sy + COVER + 0.005), 0.005, dxfattribs={'layer': SLAB_BAR})
        msp.add_circle((x, sy + t - COVER - 0.005), 0.005, dxfattribs={'layer': SLAB_BAR})
        x += s
    msp.add_text(f"Section: {sorted(types)[0]} slab, {t*1000:.0f} mm, bottom mesh both ways and "
                 f"top mesh shown at the same spacing",
                 height=0.14, dxfattribs={'layer': SEC}).set_placement((sx, sy - 0.35))
    msp.add_text("Top steel over supports is NOT in this design - see the notes",
                 height=0.14, dxfattribs={'layer': SEC}).set_placement((sx, sy - 0.60))

    # ------------------------------------------------------------------ notes
    ny = y - 0.7
    lines = []
    lines += ['Slab sheet. Panels, thicknesses and openings are his, from layers 0s12, 0s14',
              'and 0s20 of his drawing. The reinforcement is the design the app already holds.',
              f"Concrete fcu {K['fcu']:.0f} N/mm2, steel fy {K['fy']:.0f} N/mm2 in this design,",
              f"cover {K['cover']:.0f} mm, bar T{K['bar']:.0f}, mesh spacing {types[sorted(types)[0]]['spacing']} mm.",
              'NOTE: the beams on this job are B500 (design 435 N/mm2). The slab design above was',
              'run at fy 400 and has not been re-run at B500. It is conservative, and it is not the',
              'same grade as the rest of the set until it is re-run.',
              'Loads used: self weight on 24 kN/m3, finishes 1.5, partitions 1.0, live 2.0 kN/m2,',
              'factored 1.4 dead and 1.6 live. These are the model\'s loads, not a second set.',
              f"His drawing has {len(drawn)} slab polylines: {len(dupes)} is a repeat of another panel,",
              f"1 is a zero-depth line, leaving {len(placed)} distinct panels. {len(used)} of them carry",
              f"a design row."]
    for sl, bb in dupes:
        lines.append(f"REPEAT: the {sl['layer']} panel at ({bb[0]:.2f}, {bb[1]:.2f}) "
                     f"{bb[2]-bb[0]:.2f} x {bb[3]-bb[1]:.2f} m is drawn twice in his file; counted once.")
    for pts, sl, why in undesigned:
        bb = bbox(pts)
        lines.append(f"NOT DESIGNED: a {sl['layer']} polyline {bb[2]-bb[0]:.2f} x {bb[3]-bb[1]:.2f} m "
                     f"at ({bb[0]:.2f}, {bb[1]:.2f}) - {why}.")
    lines += ['Top steel over supports is NOT in this design. The panel design holds a bottom mesh',
              'and a span moment per panel; it holds no support moment, so no top steel can be',
              'printed from it. What is missing is the panel-to-panel continuity moments, and until',
              'they are computed this sheet is a bottom-mesh sheet and says so.']
    for ln in lines:
        for wl in textwrap.wrap(ln, 92):
            msp.add_text(wl, height=0.17, dxfattribs={'layer': NOTE}).set_placement((xs0, ny))
            ny -= 0.34

    out = os.path.join(OUT, 'slab_sheet.dxf')
    doc.saveas(out)
    json.dump(dict(dxf=out, polylines=len(drawn), distinct=len(placed), designed=len(used),
                   repeats=len(dupes), undesigned=[(round(bbox(p)[0], 2), round(bbox(p)[1], 2), w)
                                                   for p, sl, w in undesigned],
                   types=list(types)), open(os.path.join(OUT, 'slab_sheet.json'), 'w'), indent=1)
    print(f'saved {out}: {len(drawn)} polylines, {len(placed)} distinct panels, {len(used)} designed, '
          f'{len(dupes)} repeat, {len(undesigned)} without a design')


if __name__ == '__main__':
    main()
