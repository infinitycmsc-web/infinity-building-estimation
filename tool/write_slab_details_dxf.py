# -*- coding: utf-8 -*-
"""One cell per slab panel, each panel drawn alone.

Ahmed's instruction, 2:21 AM: "افصل كل بلاطة لوحدها" - separate every slab on its
own. Every panel gets a cell: its outline alone, its two dimensions on the outline
with extension lines, its thickness, bars, spacing and span, and its schedule row
under it. The 0s20 plate gets a full row across the sheet.

Every number on a cell is checked against the outline it sits on before it is
printed: the area printed is the outline's own width x height, and a schedule row
is only attached to a panel when its Lx and Ly match the outline's dimensions. A
panel with no matched row says exactly that, and a zero-size polyline says it is a
line rather than a panel.
"""
import json, math, os
import ezdxf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

GRID_L, CELL_TXT, CELL_DIM, CELL_BAR, CELL_ARROW, NOTE = (
    'INF-DET-GRID', 'INF-DET-TEXT', 'INF-DET-DIM', 'INF-DET-BAR', 'INF-DET-ARROW', 'INF-DET-NOTES')
LAYERS = [(GRID_L, 8), (CELL_TXT, 7), (CELL_DIM, 3), (CELL_BAR, 5), (CELL_ARROW, 1), (NOTE, 7)]

CW, CH, COLS, MARGIN = 8.4, 7.6, 5, 1.2
LABEL_H, TEXT_H = 0.75, 2.55          # bands inside a cell, from its top and its bottom


def bbox(pts):
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


def area(pts):
    a = 0.0
    for i in range(len(pts)):
        x1, y1 = pts[i]; x2, y2 = pts[(i + 1) % len(pts)]
        a += x1 * y2 - x2 * y1
    return abs(a) / 2


def match_rows(panels, rows):
    """Attach a schedule row to a panel only when the row's own dimensions are the
    panel's dimensions. Nearest corner breaks ties. Returns panel index -> row."""
    used, out = set(), {}
    for i, s in enumerate(panels):
        bx0, by0, bx1, by1 = bbox(s['pts'])
        w, h = bx1 - bx0, by1 - by0
        best, bd = None, 1e9
        for j, r in enumerate(rows):
            if j in used:
                continue
            dims_ok = (abs(r['Lx'] - w) < 0.03 and abs(r['Ly'] - h) < 0.03) or \
                      (abs(r['Lx'] - h) < 0.03 and abs(r['Ly'] - w) < 0.03)
            if not dims_ok:
                continue
            d = (r['x'] - bx0) ** 2 + (r['y'] - by0) ** 2
            if d < bd:
                best, bd = j, d
        if best is not None:
            used.add(best)
            out[i] = rows[best]
    return out


def cell(msp, x0, y0, w_cell, h_cell, label, pts, row, notes, box_w, box_h):
    # the cell's own rule
    for a, b in (((x0, y0), (x0 + w_cell, y0)), ((x0 + w_cell, y0), (x0 + w_cell, y0 + h_cell)),
                 ((x0 + w_cell, y0 + h_cell), (x0, y0 + h_cell)), ((x0, y0 + h_cell), (x0, y0))):
        msp.add_line(a, b, dxfattribs={'layer': GRID_L})
    # label band, with its own rule under it
    msp.add_text(label, height=0.28, dxfattribs={'layer': CELL_TXT}).set_placement(
        (x0 + 0.35, y0 + h_cell - 0.48))
    msp.add_line((x0, y0 + h_cell - LABEL_H), (x0 + w_cell, y0 + h_cell - LABEL_H),
                 dxfattribs={'layer': GRID_L})

    bx0, by0, bx1, by1 = bbox(pts)
    w, h = bx1 - bx0, by1 - by0
    # drawing band: between the label rule and the text band, with room for the
    # dimensions on the left and underneath
    dy0, dy1 = y0 + TEXT_H + 0.55, y0 + h_cell - LABEL_H - 0.25
    dh = dy1 - dy0
    avail_w = w_cell - 1.9
    k = min(avail_w / max(w, 1e-6), dh / max(h, 1e-6)) if w > 1e-6 and h > 1e-6 else 1.0
    ox = x0 + 1.35 + (avail_w - w * k) / 2 - bx0 * k
    oy = dy0 + (dh - h * k) / 2 - by0 * k
    drawn = [(ox + p[0] * k, oy + p[1] * k) for p in pts]
    for j in range(len(drawn)):
        msp.add_line(drawn[j], drawn[(j + 1) % len(drawn)], dxfattribs={'layer': CELL_BAR})

    if w > 1e-6 and h > 1e-6:
        xs = [q[0] for q in drawn]; ys = [q[1] for q in drawn]
        xmin, xmax, ymin, ymax = min(xs), max(xs), min(ys), max(ys)
        # the long dimension under the shape, the short one on its left, each with
        # extension lines back to the corners so neither can be read as the neighbour's
        msp.add_line((xmin, ymin - 0.12), (xmin, ymin - 0.45), dxfattribs={'layer': CELL_DIM})
        msp.add_line((xmax, ymin - 0.12), (xmax, ymin - 0.45), dxfattribs={'layer': CELL_DIM})
        msp.add_line((xmin, ymin - 0.30), (xmax, ymin - 0.30), dxfattribs={'layer': CELL_DIM})
        msp.add_text(f'{w:.2f}', height=0.22, dxfattribs={'layer': CELL_DIM}).set_placement(
            ((xmin + xmax) / 2 - 0.28, ymin - 0.24))
        msp.add_line((xmin - 0.12, ymin), (xmin - 0.45, ymin), dxfattribs={'layer': CELL_DIM})
        msp.add_line((xmin - 0.12, ymax), (xmin - 0.45, ymax), dxfattribs={'layer': CELL_DIM})
        msp.add_line((xmin - 0.30, ymin), (xmin - 0.30, ymax), dxfattribs={'layer': CELL_DIM})
        msp.add_text(f'{h:.2f}', height=0.22, dxfattribs={'layer': CELL_DIM}).set_placement(
            (xmin - 0.95, (ymin + ymax) / 2 - 0.08))

    for j, ln in enumerate(notes):
        msp.add_text(ln, height=0.19, dxfattribs={'layer': CELL_TXT}).set_placement(
            (x0 + 0.35, y0 + TEXT_H - 0.35 - j * 0.34))


def main():
    geo = D('plan_geometry.json')
    des = D('slab_design.json')
    panels = [s for s in geo['slabs'] if s['layer'] in ('0s12', '0s14')]
    plate = [s for s in geo['slabs'] if s['layer'] == '0s20' and max(p[0] for p in s['pts']) > 45]
    panels.sort(key=lambda s: (-round(max(p[1] for p in s['pts']), 1), min(p[0] for p in s['pts'])))
    rows = match_rows(panels, des['panels'])

    doc = ezdxf.new()
    for name, col in LAYERS:
        doc.layers.add(name, color=col)
    msp = doc.modelspace()

    nrows = (len(panels) + COLS - 1) // COLS
    sheet_w = COLS * CW + 2 * MARGIN
    sheet_h = nrows * CH + 2 * CH + 2 * MARGIN + 2.0
    msp.add_text('SLAB DETAILS - EVERY PANEL ON ITS OWN', height=0.55,
                 dxfattribs={'layer': NOTE}).set_placement((MARGIN, sheet_h - 1.3))
    msp.add_text(f'{len(panels)} one-way panels from his 0s12 / 0s14 layers, then the 0s20 plate on its own row. '
                 f'Dimensions are on the outline; the area in each cell is the outline\'s own width x height.',
                 height=0.24, dxfattribs={'layer': NOTE}).set_placement((MARGIN, sheet_h - 2.1))

    unmatched = []
    for i, s in enumerate(panels):
        r, c = divmod(i, COLS)
        x0 = MARGIN + c * CW
        y0 = sheet_h - 3.2 - (r + 1) * CH
        bx0, by0, bx1, by1 = bbox(s['pts'])
        w, h = bx1 - bx0, by1 - by0
        row = rows.get(i)
        label = f'{s["layer"]}  #{i + 1}'
        if row:
            notes = [f'{row["t"]*1000:.0f} mm   T10@{row["s"]:.0f} both ways',
                     f'{row["mark"]}  governs {row["governs"]}',
                     f'span {row["L"]:.2f} m   M {row["M"]:.1f} kNm/m   As {row["Asr"]:.0f} / {row["Asp"]:.0f}',
                     f'area {w*h:.2f} m2  (outline {w:.2f} x {h:.2f})']
        elif w < 0.05 or h < 0.05:
            notes = ['his polyline has zero width: a line, not a panel',
                     f'outline {w:.2f} x {h:.2f} m - no design possible']
        else:
            notes = ['NO MATCHED SCHEDULE ROW YET',
                     f'outline {w:.2f} x {h:.2f} m, area {w*h:.2f} m2',
                     'not designed by this run; named, not guessed']
            unmatched.append((label, round(w, 2), round(h, 2)))
        cell(msp, x0, y0, CW, CH, label, s['pts'], row, notes, 5.2, 3.4)

    # the plate: a full row across the sheet
    if plate:
        p = plate[0]
        y0 = sheet_h - 3.2 - (nrows + 1) * CH
        fs = D('flat_slab.json') if os.path.exists(os.path.join(DOCS, 'flat_slab.json')) else None
        bx0, by0, bx1, by1 = bbox(p['pts'])
        w, h = bx1 - bx0, by1 - by0
        notes = [f'{fs["T"]:.0f} mm  d {fs["dTop"]:.0f} both ways' if fs else '200 mm, both ways',
                 f'bottom {fs["meshBotAs"]:.0f} mm2/m, top {fs["meshTopAs"]:.0f} mm2/m' if fs else '',
                 'top over columns: designed on sheet A25, not drawn here',
                 'column strips NOT drawn yet - this is the outline only',
                 'punching: no column marks, loads or framing in the right block -',
                 'tributary area only, on sheet B1; not a frame result',
                 f'outline {w:.2f} x {h:.2f} m, area {w*h:.2f} m2 (bounding box; {area(p["pts"]):.0f} m2 actual)']
        cell(msp, MARGIN, y0, COLS * CW, CH, f'0s20  PLATE  {w:.2f} x {h:.2f} m  (slanted north edge, stepped south edge)',
             p['pts'], None, [n for n in notes if n], 14.0, 4.2)

    out = os.path.join(OUT, 'slab_details.dxf')
    doc.saveas(out)
    print(f'saved {out}: {len(panels)} panel cells + plate, {nrows} rows')
    print('matched rows', len(rows), 'of', len(panels))
    print('unmatched:', unmatched)
    json.dump(dict(dxf=out, cells=len(panels) + (1 if plate else 0), matched=len(rows),
                   unmatched=unmatched), open(os.path.join(OUT, 'slab_details.json'), 'w'), indent=1)


if __name__ == '__main__':
    main()
