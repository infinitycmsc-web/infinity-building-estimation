# -*- coding: utf-8 -*-
"""Read the b column back out of the RENDERED table and compare it to the schedule.

The DXF can be right and the image can still be of a different build: that happened
tonight, so the last step is to look at the picture. This renders the table on its own,
reads the digits with OCR, and fails if any member's b in the image is not the b in the
row the sheet prints.
"""
import csv, json, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tool'))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))


def main():
    from render_beam_dxf import render
    rows = D('beam_rebar.json')
    rows = rows if isinstance(rows, list) else rows['rows']
    want = {r['mark']: int(r['b']) for r in rows}
    dxf = os.path.join(OUT, 'beam_rebar.dxf')
    png = os.path.join(OUT, 'table_read.png')
    # the table's own corner: the sheet puts it right of the plan, under the title
    render(dxf, png, (20, 36), 300, zoom=(43.9, 59.6, 6.9, 28.6))
    tsv = os.path.join(OUT, 'table_read.tsv')
    subprocess.run(['tesseract', png, os.path.join(OUT, 'table_read'), '--psm', '6', 'tsv'],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    toks = []
    with open(tsv) as f:
        for r in csv.DictReader(f, delimiter='\t', quoting=csv.QUOTE_NONE):
            t = (r.get('text') or '').strip()
            if not t:
                continue
            try:
                toks.append((int(r['top']), int(r['left']), t))
            except (KeyError, ValueError):
                continue
    beam = [(y, x) for y, x, t in toks if t == 'beam']
    if not beam:
        print('could not find the table header in the rendered table')
        return 1
    hy, hx = min(beam)
    col = [(x, t) for y, x, t in toks if abs(y - hy) < 30 and x > hx and t.startswith('b')]
    if not col:
        print('could not find the b mm column in the rendered table')
        return 1
    bx = sorted(col)[0][0]
    marks = [(y, x, t) for y, x, t in toks if re.fullmatch(r'B\d+', t)]
    # row height comes from the rows themselves: the table's spacing sets how far a
    # cell can sit from its mark, so a different render size needs no new constant
    ys = sorted({y for y, x, t in marks})
    gaps = sorted(b - a for a, b in zip(ys, ys[1:]) if b - a > 5)
    tol = (gaps[len(gaps) // 2] * 0.45) if gaps else 45
    got = {}
    for y, x, t in marks:
        cand = [(abs(yy - y), tt) for yy, xx, tt in toks
                if abs(yy - y) <= tol and xx > bx - 60 and abs(xx - bx) < 260]
        if cand:
            cand.sort()
            got[t] = re.sub(r'[^0-9]', '', cand[0][1])
    # a cell the OCR reads as letters (it reads a 9 as an O in this font) is named as
    # unreadable, not guessed at. More than two of those means the image is not being
    # read at all, which is a failure of the check rather than of the drawing.
    bad = [(m, v, want[m]) for m, v in got.items() if m in want and v.isdigit() and v != str(want[m])]
    unread = sorted((m for m in want if m not in got or not got[m].isdigit()),
                    key=lambda s: int(s[1:]))
    print(f'table rows read from the image: {len(got)} of {len(want)}')
    print(f'rows whose b in the image is not the row\'s b: {len(bad)}')
    for b in bad[:12]:
        print('  ', b)
    if unread:
        print(f'  unreadable in the image ({len(unread)}): ' + ' '.join(unread))
    tw = sorted(m for m, v in got.items() if v == '250')
    print(f'members the image shows at 250: {len(tw)} - ' + ' '.join(sorted(tw, key=lambda s: int(s[1:]))))
    json.dump(dict(read=got, bad=bad, unread=unread),
              open(os.path.join(OUT, 'table_read.json'), 'w'), indent=1)
    if len(unread) > 2:
        print('the check could not read the image: too many rows unreadable to trust it')
        return 1
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
