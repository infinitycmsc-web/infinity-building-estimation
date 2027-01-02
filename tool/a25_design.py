# -*- coding: utf-8 -*-
"""A25, the left plate, designed by the equivalent-frame route (route B).

Everything here is computed: w and t and d out of docs/flat_slab.json, fcu and fy
out of tool/basis.py, the spans out of his plan, the bar areas out of pi d2/4.
The method, named on the sheet:

  M0        = w L^2 / 8                     the static moment of the strip
  negative  = 0.65 M0, positive = 0.35 M0   the code split for an interior span
  column strip takes 75% of the negative and 60% of the positive over half the
  panel width, i.e. 1.5x and 1.2x per metre; the middle strip takes the rest,
  0.5x and 0.8x per metre.

The strip moments from flat_slab.py are carried on the sheet as the check: they
are the elastic moments at the column axes, and the code route must not fall
below... no. They are printed so the two can be compared, not to size the steel.
"""
import json, math, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tool'))
from basis import FCU, FY, FY_PRINT

DOCS = os.path.join(ROOT, 'docs')
FS = json.load(open(os.path.join(DOCS, 'flat_slab.json')))

W = FS['W']
T = FS['T']
D = FS['dTop']
B = 1000.0
NEG, POS = 0.65, 0.35            # the code split of M0
SH_NEG_COL, SH_NEG_MID = 0.75, 0.25
SH_POS_COL, SH_POS_MID = 0.60, 0.40
MIN_RATIO = 0.0015               # 0.15% of the gross section, as the Set A table uses
MIN_AS = MIN_RATIO * B * T       # 300 mm2/m at 200 mm

BARS = sorted([(10, 200), (10, 150), (10, 125), (12, 200), (12, 175), (12, 150),
               (12, 125), (12, 100), (16, 300), (16, 250), (16, 200), (16, 175),
               (16, 150)], key=lambda b: math.pi * b[0] * b[0] / 4.0 * 1000.0 / b[1])
AREA = lambda dia: math.pi * dia * dia / 4.0
As_bar = lambda dia, s: AREA(dia) * 1000.0 / s


def as_for(M):
    """Steel for a moment M kNm/m on b=1000, d, fcu, fy. Returns (As, z)."""
    if M <= 0:
        return 0.0, D
    k = M * 1e6 / (0.67 * FCU * B * D * D)
    if k >= 0.156:
        raise ValueError('section over-reinforced at M=%.1f k=%.3f' % (M, k))
    As = 0.67 * FCU * B * D / FY * (1 - math.sqrt(1 - 2 * k))
    a = As * FY / (0.67 * FCU * B)
    return As, D - a / 2.0


def pick(As_req):
    for dia, s in BARS:
        if As_bar(dia, s) >= As_req:
            return dia, s, As_bar(dia, s)
    raise ValueError('no bar covers %.0f' % As_req)


def lines():
    """One row per column line: its governing span and the elastic moments."""
    out = []
    for k in sorted(FS['linesY'], key=float):
        mem = FS['linesY'][k]
        Ls = [m['L'] for m in mem]
        sup = []
        sag = []
        for m in mem:
            M = m['M']
            sup += [M[0], M[-1]]
            sag.append(-min(M))
        out.append(dict(y=float(k), L=max(Ls), spans=Ls,
                        M_el_neg=max(sup), M_el_pos=max(sag)))
    return out


def design():
    rows = []
    for r in lines():
        M0 = W * r['L'] ** 2 / 8.0
        Mn = NEG * M0
        Mp = POS * M0
        Mnc, Mnk = Mn * 2 * SH_NEG_COL, Mn * 2 * SH_NEG_MID
        Mpc, Mpk = Mp * 2 * SH_POS_COL, Mp * 2 * SH_POS_MID
        as_nc, z_nc = as_for(Mnc)
        as_pc, z_pc = as_for(Mpc)
        as_nk, _ = as_for(Mnk)
        as_pk, _ = as_for(Mpk)
        rows.append(dict(r, M0=M0, Mn=Mn, Mp=Mp, Mnc=Mnc, Mnk=Mnk, Mpc=Mpc, Mpk=Mpk,
                         as_nc=as_nc, as_pc=as_pc, z_nc=z_nc, z_pc=z_pc,
                         as_nk=max(as_nk, MIN_AS), as_pk=max(as_pk, MIN_AS),
                         min_nk=as_nk < MIN_AS, min_pk=as_pk < MIN_AS,
                         el_neg_col=2 * SH_NEG_COL * r['M_el_neg'],
                         as_el_neg=as_for(2 * SH_NEG_COL * r['M_el_neg'])[0]))
    gov_n = max(rows, key=lambda r: r['as_nc'])
    gov_p = max(rows, key=lambda r: r['as_pc'])
    return rows, gov_n, gov_p


if __name__ == '__main__':
    rows, gn, gp = design()
    print('w %.2f  T %.0f  d %.1f  fcu %.0f  fy %.2f (print %s)  MIN_AS %.0f' %
          (W, T, D, FCU, FY, FY_PRINT, MIN_AS))
    for r in rows:
        print('y %5.1f Ln %5.2f M0 %6.2f | neg %.2f x1.5=%.2f As %.0f (z %.1f) | pos %.2f x1.2=%.2f As %.0f (z %.1f) | mid %.0f/%.0f | el.neg %.2f -> %.0f'
              % (r['y'], r['L'], r['M0'], r['Mn'], r['Mnc'], r['as_nc'], r['z_nc'],
                 r['Mp'], r['Mpc'], r['as_pc'], r['z_pc'], r['as_nk'], r['as_pk'],
                 r['M_el_neg'], r['as_el_neg']))
    print('governing neg %.0f at y %.2f Ln %.2f' % (gn['as_nc'], gn['y'], gn['L']), pick(gn['as_nc']))
    print('governing pos %.0f at y %.2f Ln %.2f' % (gp['as_pc'], gp['y'], gp['L']), pick(gp['as_pc']))
    print('bars in a 2.00 m band at 300: %d, covering %.2f m' % (math.floor(2000/300)+1, 6*0.3))
