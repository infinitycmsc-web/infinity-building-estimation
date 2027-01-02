# -*- coding: utf-8 -*-
"""A cover sheet for one block's slab set: its name, its panel count, its own
schedule, its own notes. No row from the other block appears on it."""
import json, os
import ezdxf
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
BORDER, TITLE, BODY = 'INF-COV-BORDER', 'INF-COV-TITLE', 'INF-COV-TEXT'
PW, PH = 42.0, 29.7
M = 1.6

def main():
    setname = os.environ.get('PLAN_SET', 'A')
    geo = D('plan_geometry.json'); des = D('slab_design.json')
    if setname == 'B':
        title = 'SET B  -  RIGHT BLOCK  -  FLAT PLATE'
        rows = []
        n = 1
        notes = ['One sheet: the 0s20 flat plate, 13.00 x 24.15 m bounding box, 297 m2 actual.',
                 'Bottom mesh and top over the column strips are designed at fy 435; neither is drawn yet.',
                 'The plate sheet is HELD: its printed top steel (3T16/m = 603 mm2/m) is below the design',
                 'requirement of 955 mm2/m and is being corrected. Do not issue this set until it is replaced.',
                 'Punching: worst column C58, 176 kN against 257 kN, ratio 0.68 at 200 mm.',
                 'fy 435 N/mm2 (B500 = 500/1.15), fcu 25 - one basis for the whole group.']
    else:
        title = 'SET A  -  LEFT BLOCK  -  SOLID SLABS ON BEAMS'
        panels = [s for s in geo['slabs'] if s['layer'] in ('0s12', '0s14')]
        panels.sort(key=lambda s: (-round(max(p[1] for p in s['pts']), 1), min(p[0] for p in s['pts'])))
        rows = []
        for i, s in enumerate(panels):
            xs = [p[0] for p in s['pts']]; ys = [p[1] for p in s['pts']]
            w, h = max(xs) - min(xs), max(ys) - min(ys)
            r = None
            if w >= 0.05 and h >= 0.05:
                for q in des['panels']:
                    if (abs(q['Lx'] - w) < 0.03 and abs(q['Ly'] - h) < 0.03) or \
                       (abs(q['Lx'] - h) < 0.03 and abs(q['Ly'] - w) < 0.03):
                        r = q; break
            # the sheet number is the position in this list, so the cover and the
            # sheets carry the same number for the same outline - the zero-height
            # line keeps its number and is labelled as a line, not dropped
            rows.append((f'A{i+1}', s['layer'], w, h, r))
        n = len(rows)
        notes = [f'{n} outlines, one sheet each: {sum(1 for r in rows if r[4])} panels and '
                 f'{sum(1 for r in rows if not r[4])} outline that is a line, not a panel (labelled below).',
                 'Thicknesses 120 and 140 mm, T10@200 both ways, cover 20 mm.',
                 'Top steel over supports is not in the design: this set is a bottom-mesh set and says so.',
                 'fy 435 N/mm2 (B500 = 500/1.15), fcu 25 - one basis for the whole group.',
                 'The beams these panels sit on are a separate left-block sheet, not part of this set.']

    doc = ezdxf.new()
    for nm, col in ((BORDER, 8), (TITLE, 7), (BODY, 7)):
        doc.layers.add(nm, color=col)
    msp = doc.modelspace()
    for a, b in (((0, 0), (PW, 0)), ((PW, 0), (PW, PH)), ((PW, PH), (0, PH)), ((0, PH), (0, 0))):
        msp.add_line(a, b, dxfattribs={'layer': BORDER})
    msp.add_text(title, height=1.0, dxfattribs={'layer': TITLE}).set_placement((M + 0.6, PH - 2.6))
    msp.add_text(f'SET {setname}   cover   {n} drawing sheet(s) follow', height=0.55,
                 dxfattribs={'layer': TITLE}).set_placement((M + 0.6, PH - 3.8))
    y = PH - 5.6
    if setname != 'B':
        hdr = f'{"sheet":6s}{"layer":8s}{"w m":>7s}{"h m":>8s}{"t mm":>7s}{"mark":>6s}{"bars":>10s}{"As req":>8s}{"As prov":>9s}{"governs":>10s}'
        msp.add_text(hdr, height=0.42, dxfattribs={'layer': BODY}).set_placement((M + 0.6, y)); y -= 0.75
        for lab, layer, w, h, r in rows:
            line = (f'{lab:6s}{layer:8s}{w:7.2f}{h:8.2f}'
                    + (f'{r["t"]*1000:7.0f}{r["mark"]:>6s}{"T10@"+format(r["s"],".0f"):>10s}'
                       f'{r["Asr"]:8.0f}{r["Asp"]:9.0f}{r["governs"]:>10s}' if r else f'{"-":>7s}{"line":>6s}{"no panel, no design":>28s}'))
            msp.add_text(line, height=0.42, dxfattribs={'layer': BODY}).set_placement((M + 0.6, y)); y -= 0.66
    y -= 0.3
    for ln in notes:
        msp.add_text(ln, height=0.42, dxfattribs={'layer': BODY}).set_placement((M + 0.6, y)); y -= 0.66
    out = os.path.join(OUT, f'set_{setname}_cover.dxf')
    doc.saveas(out)
    print('saved', out, 'rows', len(rows))

if __name__ == '__main__':
    main()
