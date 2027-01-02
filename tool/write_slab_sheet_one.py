# -*- coding: utf-8 -*-
"""One slab panel, one sheet, drawn alone at a scale that fills the page.

Ahmed, 2:25 AM: "each slab gets its own drawing, at its own real scale, on its own
sheet" - the 25-cell grid was the opposite of what he asked for. This writes a
single page per panel. PLAN_PANEL picks the panel by its index in the same order
the detail sheet used; PLAN_SHEET_NO and PLAN_SHEET_OF are printed on it.
"""
import json, math, os, sys
import ezdxf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

BORDER, TITLE, BODY, BAR, DIM = 'INF-SH-BORDER', 'INF-SH-TITLE', 'INF-SH-TEXT', 'INF-SH-BAR', 'INF-SH-DIM'
PW, PH = 42.0, 29.7          # A3 in drawing units, so 1 unit = 10 mm at A3
M = 1.6


def bbox(pts):
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


def main():
    idx = int(os.environ.get('PLAN_PANEL', '0'))
    no = os.environ.get('PLAN_SHEET_LABEL') or os.environ.get('PLAN_SHEET_NO', '1')
    of = os.environ.get('PLAN_SHEET_OF', '26')
    setname = os.environ.get('PLAN_SET', 'A')
    geo = D('plan_geometry.json')
    des = D('slab_design.json')
    if os.environ.get('PLAN_PLATE'):
        plates = [s for s in geo['slabs'] if s['layer'] == '0s20' and max(p[0] for p in s['pts']) > 45]
        panels = plates
    else:
        panels = [s for s in geo['slabs'] if s['layer'] in ('0s12', '0s14')]
    if not os.environ.get('PLAN_PLATE'):
        panels.sort(key=lambda s: (-round(max(p[1] for p in s['pts']), 1), min(p[0] for p in s['pts'])))
    s = panels[idx]
    bx0, by0, bx1, by1 = bbox(s['pts'])
    w, h = bx1 - bx0, by1 - by0
    row = None
    for r in ([] if os.environ.get('PLAN_PLATE') else des['panels']):
        ok = (abs(r['Lx'] - w) < 0.03 and abs(r['Ly'] - h) < 0.03) or \
             (abs(r['Lx'] - h) < 0.03 and abs(r['Ly'] - w) < 0.03)
        if ok:
            row = r
            break

    doc = ezdxf.new()
    for name, col in ((BORDER, 8), (TITLE, 7), (BODY, 7), (BAR, 5), (DIM, 3)):
        doc.layers.add(name, color=col)
    msp = doc.modelspace()
    for a, b in (((0, 0), (PW, 0)), ((PW, 0), (PW, PH)), ((PW, PH), (0, PH)), ((0, PH), (0, 0))):
        msp.add_line(a, b, dxfattribs={'layer': BORDER})

    if min(w, h) < 0.6:
        # his file carries one 0s14 outline with zero height: a line, not a panel.
        # It is not a slab and it must not be drawn as one, so this sheet says so
        # and carries no design - the numbering still runs through it so no sheet
        # number is silently missing.
        msp.add_text(f'SET A - LEFT BLOCK - {s["layer"]} outline {no}: a line, not a panel',
                     height=0.85, dxfattribs={'layer': TITLE}).set_placement((M + 0.6, PH - 2.2))
        msp.add_text(f'SET {setname}   sheet {no} of {of}', height=0.5,
                     dxfattribs={'layer': TITLE}).set_placement((PW - 7.5, PH - 2.0))
        for j, ln in enumerate([
                f'this {s["layer"]} outline is {w:.2f} x {h:.2f} m: a line, not a panel.',
                'it carries no slab, no thickness and no steel, so it has no design row.',
                'it is kept in the numbering so that no sheet number is missing from the set.',
                f'fy 435 N/mm2 (B500 = 500/1.15), fcu 25 - one basis for the whole group']):
            msp.add_text(ln, height=0.6, dxfattribs={'layer': BODY}).set_placement((M + 0.6, 8.0 - j * 1.0))
        out = os.path.join(OUT, f'slab_panel_{idx+1:02d}.dxf')
        doc.saveas(out)
        print('saved', out, 'note sheet: zero-height outline, no panel')
        return

    _t = ('SET B - 0s20 FLAT PLATE, right block' if os.environ.get('PLAN_PLATE')
          else f'SET A - LEFT BLOCK - {s["layer"]} panel {no}')
    msp.add_text(_t, height=0.85,
                 dxfattribs={'layer': TITLE}).set_placement((M + 0.6, PH - 2.2))
    msp.add_text(f'SET {setname}   sheet {no} of {of}', height=0.5, dxfattribs={'layer': TITLE}).set_placement(
        (PW - 7.5, PH - 2.0))

    # the panel fills the drawing area
    dw, dh = PW - 2 * M - 7.0, PH - 12.5
    k = min(dw / w, dh / h)
    ox = M + 3.5 + (dw - w * k) / 2 - bx0 * k
    oy = 6.0 + (dh - h * k) / 2 - by0 * k
    drawn = [(ox + p[0] * k, oy + p[1] * k) for p in s['pts']]
    for j in range(len(drawn)):
        msp.add_line(drawn[j], drawn[(j + 1) % len(drawn)], dxfattribs={'layer': BAR})

    xs = [q[0] for q in drawn]; ys = [q[1] for q in drawn]
    xmin, xmax, ymin, ymax = min(xs), max(xs), min(ys), max(ys)
    msp.add_line((xmin, ymin - 0.35), (xmin, ymin - 1.2), dxfattribs={'layer': DIM})
    msp.add_line((xmax, ymin - 0.35), (xmax, ymin - 1.2), dxfattribs={'layer': DIM})
    msp.add_line((xmin, ymin - 0.8), (xmax, ymin - 0.8), dxfattribs={'layer': DIM})
    msp.add_text(f'{w:.2f}', height=0.55, dxfattribs={'layer': DIM}).set_placement(
        ((xmin + xmax) / 2 - 0.6, ymin - 0.68))
    msp.add_line((xmin - 0.35, ymin), (xmin - 1.2, ymin), dxfattribs={'layer': DIM})
    msp.add_line((xmin - 0.35, ymax), (xmin - 1.2, ymax), dxfattribs={'layer': DIM})
    msp.add_line((xmin - 0.8, ymin), (xmin - 0.8, ymax), dxfattribs={'layer': DIM})
    msp.add_text(f'{h:.2f}', height=0.55, dxfattribs={'layer': DIM}).set_placement(
        (xmin - 2.3, (ymin + ymax) / 2 - 0.2))

    lines = []
    if row:
        lines = [
            f'{row["t"]*1000:.0f} mm thick   T10@{row["s"]:.0f} both ways',
            f'{row["mark"]}   governs {row["governs"]}   span {row["L"]:.2f} m   M {row["M"]:.1f} kNm/m',
            f'As required {row["Asr"]:.0f} mm2/m, provided {row["Asp"]:.0f} mm2/m',
            f'outline {w:.2f} x {h:.2f} m, area {w*h:.2f} m2',
            f'fy {des["constants"]["fy"]:.0f} N/mm2 (B500 = 500/1.15), fcu {des["constants"]["fcu"]:.0f}'
            ' - one basis for the whole group',
        ]
    elif os.environ.get('PLAN_PLATE'):
        fs = D('flat_slab.json') if os.path.exists(os.path.join(DOCS, 'flat_slab.json')) else None
        lines = [
            f'{fs["T"]:.0f} mm, d {fs["dTop"]:.0f}, both ways' if fs else '200 mm both ways',
            f'bottom {fs["meshBotAs"]:.0f} mm2/m, top {fs["meshTopAs"]:.0f} mm2/m' if fs else '',
            'top over columns: designed on sheet A25, 2.0 m band - NOT DRAWN YET on this sheet',
            'punching: no column marks, loads or framing in the right block; from tributary area only',
            f'outline {w:.2f} x {h:.2f} m bounding box; {w*h:.0f} m2 box, actual area in the notes',
            'fy 435 N/mm2 (B500 = 500/1.15), fcu 25 - one basis for the whole group',
        ]
        lines = [l for l in lines if l]
    else:
        lines = ['no schedule row matched this panel']
    for j, ln in enumerate(lines):
        msp.add_text(ln, height=0.55, dxfattribs={'layer': BODY}).set_placement((M + 0.6, 4.7 - j * 0.72))
    for j, ln in enumerate([] if os.environ.get('PLAN_PLATE') else
                           ['span direction is the short way; the other way carries minimum steel',
                            'unless the panel is two-way - not yet decided']):
        msp.add_text(ln, height=0.38, dxfattribs={'layer': BODY}).set_placement(
            (M + 0.6, 1.00 - j * 0.52))

    out = os.path.join(OUT, 'slab_plate.dxf' if os.environ.get('PLAN_PLATE')
                       else f'slab_panel_{idx+1:02d}.dxf')
    doc.saveas(out)
    print('saved', out, f'{w:.2f} x {h:.2f} m, scale 1:{1000/k:.0f} at A3')


if __name__ == '__main__':
    main()
