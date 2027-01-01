# -*- coding: utf-8 -*-
"""Pin the delivered beam marks onto a fresh parse.

The app numbers members by length, so adding a member renumbers the ones shorter
than it. The marks B2..B51 are the names Ahmed has been reading for two days and
they are not allowed to move. This renames the new parse back onto the delivered
set by matching geometry, and gives any genuinely new member the next free mark.

It renames plan_geometry.json, continuity_list.json and loads_design.json together,
because all three are keyed by the same mark.
"""
import json, os, sys

DOCS = os.environ.get('PLAN_DOCS') or '/downloads'
REF = os.environ.get('PLAN_REF') or ''
OUT = os.environ.get('PLAN_OUT') or DOCS
TOL = 0.02


def key(b):
    a = (round(b['x1'], 3), round(b['y1'], 3))
    c = (round(b['x2'], 3), round(b['y2'], 3))
    return tuple(sorted((a, c)))


def match(ref_beams, new_beams):
    """new mark -> delivered mark, by geometry; the rest get fresh marks."""
    bykey = {}
    for b in ref_beams:
        bykey[key(b)] = b['mark']
    taken = set()
    rename = {}
    unmatched = []
    for b in new_beams:
        k = key(b)
        if k in bykey and bykey[k] not in taken:
            rename[b['mark']] = bykey[k]
            taken.add(bykey[k])
        else:
            unmatched.append(b)
    used = {int(m[1:]) for m in taken}
    nxt = max([int(b['mark'][1:]) for b in ref_beams] + [0]) + 1
    for b in unmatched:
        while nxt in used:
            nxt += 1
        rename[b['mark']] = f'B{nxt}'
        used.add(nxt)
        nxt += 1
    return rename, unmatched


def main():
    if not REF:
        print('PLAN_REF must point at the delivered plan_geometry.json')
        return 2
    ref = json.load(open(REF))['beams']
    geo = json.load(open(os.path.join(DOCS, 'plan_geometry.json')))
    rename, unmatched = match(ref, geo['beams'])
    moved = [k for k, v in rename.items() if k != v]
    geo['beams'] = [dict(b, mark=rename[b['mark']]) for b in geo['beams']]
    json.dump(geo, open(os.path.join(OUT, 'plan_geometry.json'), 'w'), indent=1)

    for f in ('continuity_list.json', 'loads_design.json'):
        p = os.path.join(DOCS, f)
        if not os.path.exists(p):
            continue
        rows = json.load(open(p))
        if isinstance(rows, list):
            for r in rows:
                if isinstance(r, dict):
                    for k in ('member', 'mark'):
                        if k in r and r[k] in rename:
                            r[k] = rename[r[k]]
            json.dump(rows, open(os.path.join(OUT, f), 'w'), indent=1)

    print(f'delivered marks {len(ref)}, parsed members {len(geo["beams"])}, '
          f'renamed {len(moved)}, new {len(unmatched)}')
    for b in unmatched:
        print(f'  NEW {rename[b["mark"]]}: '
              f'({b["x1"]:.3f},{b["y1"]:.3f})-({b["x2"]:.3f},{b["y2"]:.3f}) '
              f'{b["drawnWidth"]*1000:.0f} mm, layer {b["layer"]}')
    same = sum(1 for b in geo['beams'] if b['mark'] in {x['mark'] for x in ref})
    print(f'members carrying a delivered mark: {same}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
