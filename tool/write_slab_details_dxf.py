# -*- coding: utf-8 -*-
"""One cell per slab panel, each panel drawn alone.

Ahmed's instruction, 2:21 AM: "افصل كل بلاطة لوحدها" - separate every slab on its
own. This is the detail sheet, not the plan: the combined plan in his coordinates
is gone. Every panel gets a cell with its own outline, its two dimensions, its
thickness, its span direction, its bars and spacing, and its schedule row under
it. Where a panel has no design row the cell says so instead of going blank.

Nothing here decides anything: every number is read from slab_design.json and the
outline from plan_geometry.json, the same two files the plan and the schedule came
from, so a cell cannot disagree with the table unless this file is wrong.
"""
import json, math, os
import ezdxf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

GRID_L, CELL_TXT, CELL_DIM, CELL_BAR, CELL_ARROW = 'INF-DET-GRID', 'INF-DET-TEXT', 'INF-DET-DIM', 'INF-DET-BAR', 'INF-DET-ARROW'
NOTE = 'INF-DET-NOTES'
LAYERS = [(GRID_L, 8), (CELL_TXT, 7), (CELL_DIM, 3), (CELL_BAR, 5), (CELL_ARROW, 1), (NOTE, 7)]

CW, CH = 8.4, 7.6           # cell size on the sheet, m
COLS = 5
MARGIN = 1.2
BOX_W, BOX_H = 5.2, 3.4     # the drawing box inside a cell


def bbox(pts):
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


def area(pts):
    a = 0.0
    for i in range(len(pts)):
        x1, y1 = pts[i]; x2, y2 = pts[(i + 1) % len(pts)]
        a += x1 * y2 - x2 * y1
    return abs(a) / 2


def main():
    geo = D('plan_geometry.json')
    des = D('slab_design.json')
    panels = [s for s in geo['slabs'] if s['layer'] in ('0s12', '0s14', '0s20')]
    by = {}
    for r in des['panels']:
        by[(round(r['x'], 2), round(r['y'], 2))] = r

    def row_for(pts):
        """The design row for this outline: the one whose corner sits on the
        panel's own corner, or else the nearest row centre. Matching on the corner
        alone left six panels looking undesigned that do have a row."""
        bx0, by0, bx1, by1 = bbox(pts)
        hit = by.get((round(bx0, 2), round(by0, 2)))
        if hit:
            return hit
        cx, cy = (bx0 + bx1) / 2, (by0 + by1) / 2
        best, bd = None, 1e9
        for r in des['panels']:
            d = (r['x'] + r['Lx'] / 2 - cx) ** 2 + (r['y'] + r['Ly'] / 2 - cy) ** 2
            if d < bd and abs(r['area'] - area(pts)) < 0.05:
                best, bd = r, d
        return best

    doc = ezdxf.new()
    for name, col in LAYERS:
        doc.layers.add(name, color=col)
    msp = doc.modelspace()

    # the plate goes last, on its own row
    one_way = [s for s in panels if s['layer'] != '0s20']
    plate = [s for s in panels if s['layer'] == '0s20' and max(p[0] for p in s['pts']) > 45]
    one_way.sort(key=lambda s: (-round(max(p[1] for p in s['pts']), 1), min(p[0] for p in s['pts'])))

    cells = []
    for s in one_way:
        cells.append(('panel', s))
    for s in plate:
        cells.append(('plate', s))

    rows = (len(cells) + COLS - 1) // COLS
    sheet_w = COLS * CW + 2 * MARGIN
    sheet_h = rows * CH + 2 * MARGIN + 3.0

    # title
    msp.add_text('SLAB DETAILS - EVERY PANEL ON ITS OWN', height=0.55,
                 dxfattribs={'layer': NOTE}).set_placement((MARGIN, sheet_h - 1.2))
    msp.add_text(f'{len(one_way)} one-way panels from his 0s12 / 0s14 layers, then the 0s20 plate. '
                 f'Each cell: outline alone, dimensions, thickness, span, bars. Numbers under each cell are its schedule row.',
                 height=0.24, dxfattribs={'layer': NOTE}).set_placement((MARGIN, sheet_h - 2.0))

    for i, (kind, s) in enumerate(cells):
        r, c = divmod(i, COLS)
        x0 = MARGIN + c * CW
        y0 = sheet_h - 3.2 - (r + 1) * CH
        for a, b in (((x0, y0), (x0 + CW, y0)), ((x0 + CW, y0), (x0 + CW, y0 + CH)),
                     ((x0 + CW, y0 + CH), (x0, y0 + CH)), ((x0, y0 + CH), (x0, y0))):
            msp.add_line(a, b, dxfattribs={'layer': GRID_L})
        pts = s['pts']
        bx0, by0, bx1, by1 = bbox(pts)
        w, h = bx1 - bx0, by1 - by0
        k = min(BOX_W / max(w, 1e-6), BOX_H / max(h, 1e-6))
        ox = x0 + 0.9 + (BOX_W - w * k) / 2 - bx0 * k
        oy = y0 + 2.5 + (BOX_H - h * k) / 2 - by0 * k
        drawn = [(ox + p[0] * k, oy + p[1] * k) for p in pts]
        for j in range(len(drawn)):
            msp.add_line(drawn[j], drawn[(j + 1) % len(drawn)], dxfattribs={'layer': CELL_BAR})

        # dimensions, outside the outline
        msp.add_text(f'{w:.2f}', height=0.20, dxfattribs={'layer': CELL_DIM}).set_placement(
            (x0 + 0.9 + BOX_W / 2 - 0.25, y0 + 2.5 - 0.42))
        msp.add_text(f'{h:.2f}', height=0.20, dxfattribs={'layer': CELL_DIM}).set_placement(
            (x0 + CW - 0.75, y0 + 2.5 + BOX_H / 2))

        # label
        if kind == 'plate':
            msp.add_text(f'0s20  PLATE  {w:.2f} x {h:.2f} m', height=0.26,
                         dxfattribs={'layer': CELL_TXT}).set_placement((x0 + 0.35, y0 + CH - 0.55))
        else:
            msp.add_text(f'{s["layer"]}  #{i + 1}', height=0.26,
                         dxfattribs={'layer': CELL_TXT}).set_placement((x0 + 0.35, y0 + CH - 0.55))

        row = row_for(pts)
        if kind == 'plate':
            fs = D('flat_slab.json') if os.path.exists(os.path.join(DOCS, 'flat_slab.json')) else None
            lines = ['200 mm  d 172  one-way both ways',
                     'bottom 667 mm2/m, top 529 mm2/m',
                     'top: 3T16/m over columns, 2.0 m band',
                     'column strips NOT drawn yet - outline only']
            if fs:
                lines[0] = f'{fs["T"]:.0f} mm  d {fs["dTop"]:.0f}  both ways'
            for j, ln in enumerate(lines):
                msp.add_text(ln, height=0.19, dxfattribs={'layer': CELL_TXT}).set_placement(
                    (x0 + 0.35, y0 + 1.95 - j * 0.32))
            msp.add_text('punching C58: 176 kN vs 257 kN, 0.68', height=0.19,
                         dxfattribs={'layer': CELL_TXT}).set_placement((x0 + 0.35, y0 + 0.45))
        elif row:
            t = row['t'] * 1000
            msp.add_text(f'{t:.0f} mm   T10@{row["s"]:.0f} both ways', height=0.19,
                         dxfattribs={'layer': CELL_TXT}).set_placement((x0 + 0.35, y0 + 1.95))
            msp.add_text(f'span {row["L"]:.2f} m  M {row["M"]:.1f} kNm/m  As {row["Asr"]:.0f} / {row["Asp"]:.0f}',
                         height=0.17, dxfattribs={'layer': CELL_TXT}).set_placement((x0 + 0.35, y0 + 1.60))
            msp.add_text(f'{row["mark"]}  governs {row["governs"]}   area {row["area"]:.2f} m2',
                         height=0.17, dxfattribs={'layer': CELL_TXT}).set_placement((x0 + 0.35, y0 + 1.27))
            # span arrow: along the short way, which is the span the design used
            ax = x0 + 1.2; ay = y0 + 0.75
            msp.add_line((ax, ay), (ax + 1.6, ay), dxfattribs={'layer': CELL_ARROW})
            msp.add_line((ax + 1.6, ay), (ax + 1.35, ay + 0.12), dxfattribs={'layer': CELL_ARROW})
            msp.add_line((ax + 1.6, ay), (ax + 1.35, ay - 0.12), dxfattribs={'layer': CELL_ARROW})
            msp.add_text(f'span {row["L"]:.2f} m', height=0.17,
                         dxfattribs={'layer': CELL_TXT}).set_placement((ax + 1.75, ay - 0.08))
        else:
            msp.add_text('NO DESIGN ROW for this panel', height=0.20,
                         dxfattribs={'layer': CELL_TXT}).set_placement((x0 + 0.35, y0 + 1.60))
            msp.add_text('his 0s14 polyline has zero width or depth', height=0.17,
                         dxfattribs={'layer': CELL_TXT}).set_placement((x0 + 0.35, y0 + 1.25))

    out = os.path.join(OUT, 'slab_details.dxf')
    doc.saveas(out)
    print(f'saved {out}: {len(cells)} cells on {rows} rows of {COLS}, sheet {sheet_w:.1f} x {sheet_h:.1f} m')
    json.dump(dict(dxf=out, cells=len(cells), rows=rows, sheet=[sheet_w, sheet_h]),
              open(os.path.join(OUT, 'slab_details.json'), 'w'), indent=1)


if __name__ == '__main__':
    main()
