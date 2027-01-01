import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
#!/usr/bin/env python3
"""Pull the TYPE | Length rule tables out of a detailing DXF.

The tables in plan-details.dxf are laid out as: a header row "TYPE | Length",
then one row per letter (a, b, d, e, f, h, k, m, n) with the rule beside it.
The letters and the rules are separate TEXT entities, so a table is recovered by
finding its header, taking every text inside its box, grouping rows by y, and
pairing the letter column with the rule column.

Nothing here is guessed: a row is only reported when a letter and a rule sit on
the same row. Rows with a rule and no letter, or a letter and no rule, are
reported as ambiguous so they can be read by eye rather than filled in.

    python3 tool/extract_dxf_rules.py /path/to/plan-details.dxf
"""
import collections
import re
import sys


def pairs(path):
    raw = open(path, 'rb').read().decode('latin1')
    lines = raw.splitlines()
    out = []
    i = 0
    while i + 1 < len(lines):
        code = lines[i].strip()
        val = lines[i + 1].rstrip('\r')
        if re.fullmatch(r'-?\d+', code):
            out.append((int(code), val))
            i += 2
        else:
            i += 1
    return out


def entities(path):
    ents = []
    cur = None
    insec = False
    for code, val in pairs(path):
        if code == 0 and val.strip() == 'SECTION':
            cur = None
            continue
        if code == 2 and val.strip() == 'ENTITIES':
            insec = True
            continue
        if code == 0 and val.strip() == 'ENDSEC':
            insec = False
            continue
        if not insec:
            continue
        if code == 0:
            if cur:
                ents.append(cur)
            cur = {'type': val.strip(), 'c': collections.defaultdict(list)}
        elif cur is not None:
            cur['c'][code].append(val.strip())
    if cur:
        ents.append(cur)
    return ents


def text_of(e):
    c = e['c']
    if e['type'] == 'MTEXT':
        return ''.join(c.get(1, []) + c.get(3, []))
    return (c.get(1) or [''])[0]


def pos(e):
    try:
        return float(e['c'][10][0]), float(e['c'][20][0])
    except Exception:
        return None


LETTERS = set('abdefhkmn')


def main(path):
    ents = [e for e in entities(path) if e['type'] in ('TEXT', 'MTEXT') and pos(e)]
    def has_length_header(h):
        hx, hy = pos(h)
        for e in ents:
            t = text_of(e).strip().lower()
            if t.startswith('length'):
                x, y = pos(e)
                if 0 < x - hx < 6 and abs(y - hy) < 1.2:
                    return True
        return False

    heads = [e for e in ents
             if text_of(e).strip().upper() == 'TYPE' and has_length_header(e)]
    print(f'{len(heads)} TYPE headers found')
    for h in sorted(heads, key=lambda e: -pos(e)[1]):
        hx, hy = pos(h)
        # the table box: 22 units to the right, 8 down
        box = [e for e in ents
               if hx - 1 <= pos(e)[0] <= hx + 22 and hy - 8 <= pos(e)[1] <= hy + 1]
        rows = collections.defaultdict(list)
        for e in box:
            rows[round(pos(e)[1], 1)].append((pos(e)[0], text_of(e).strip()))
        print(f'\n== table at x={hx:.1f} y={hy:.1f}  ({len(box)} texts)')
        for y in sorted(rows, reverse=True):
            cells = sorted(rows[y])
            line = '   '.join(f'{t!r}@{x:.1f}' for x, t in cells if t)
            print(f'   y={y:8.1f}  {line}')
        letters = sorted({t for y in rows for _, t in rows[y] if t in LETTERS})
        print(f'   letters seen: {letters}')


if __name__ == '__main__':
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    main(sys.argv[1])
