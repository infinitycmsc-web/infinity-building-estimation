import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
# -*- coding: utf-8 -*-
"""Column capacity at the frame's real moments: a strain-compatibility
interaction diagram per section, then a biaxial load contour.

Every constant is stated so a reader can redo a row by hand:
  concrete   equivalent block 0.67 fcu over a = 0.8 x, the same block the
             beam and slab design in this repo uses (fcu 25 N/mm2)
  steel      design stress 435 N/mm2 (B500 over 1.15, tool/basis.py), Es 200000,
             strain limited to the yield strain
  concrete strain at the compression face 0.003
  axial cap  Nu = 0.35 fcu Ac + 0.67 fy As, the value already printed on his
             column sheets, so the diagram is never used above it
  biaxial    load contour (Mx/Mux)^a + (My/Muy)^a <= 1 with
             a = 1 + (1 - N/Nu), which runs from 2 at zero axial to 1 at Nu.
             The linear sum N/Nu + Mx/Mux + My/Muy is printed beside it as the
             conservative check the old sheet used.
"""
import math

import os as _os, sys as _sys
_sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from basis import FCU, FY, FY_PRINT   # one basis for the whole group: B500, 500/1.15
ES, ECU = 200000.0, 0.003
BLOCK, BLOCK_DEPTH = 0.67 * FCU, 0.8


def bar_positions(b, h, n, dia, cover=40.0, link=10.0):
    """Bars around the perimeter: four corners, the rest split between the two
    long faces, which is the distribution the column sheet draws."""
    per = max(0, (n - 4) // 2)
    xs = [cover + link + dia / 2, b - cover - link - dia / 2]
    span = b - 2 * (cover + link + dia / 2)
    for i in range(per):
        xs.append(cover + link + dia / 2 + span * (i + 1) / (per + 1))
    ys = [cover + link + dia / 2, h - cover - link - dia / 2]
    out = []
    for x in xs:
        for y in ys:
            out.append((x, y))
    return out


def section_nm(b, h, bars, dia, x, about='x'):
    """Axial and moment for a neutral axis at depth x from the compression face.
    about='x' bends about the X axis (depth h); about='y' bends about Y
    (depth b). Strains are linear, compression positive."""
    A = math.pi * dia * dia / 4.0
    if about == 'x':
        depth, width = h, b
        coord = [p[1] for p in bars]
    else:
        depth, width = b, h
        coord = [p[0] for p in bars]
    cc = depth / 2.0                     # centroid, compression face at 0
    a = BLOCK_DEPTH * x
    N = BLOCK * width * min(a, depth) / 1000.0            # kN
    M = BLOCK * width * min(a, depth) * (cc - min(a, depth) / 2.0) / 1e6   # kNm
    for d in coord:
        # strain at this bar from the linear distribution
        e = ECU * (x - d) / x if x > 1e-9 else ECU
        fs = max(-FY, min(FY, ES * e))
        N += fs * A / 1000.0
        M += fs * A * (cc - d) / 1e6
    return N, M


def envelope(b, h, bars, dia, about='x', nbins=400):
    """The interaction envelope as (N, Mmax) pairs: the axial range is cut into
    bins and each bin keeps the largest moment the section can reach there."""
    hi = (0.67 * FCU * b * h + FY * len(bars) * math.pi * dia * dia / 4) / 1000.0
    bins = [-1e18] * nbins
    x = 0.5
    while x < 20.0 * max(b, h):
        N, M = section_nm(b, h, bars, dia, x, about)
        k = int(N / hi * (nbins - 1))
        if 0 <= k < nbins:
            bins[k] = max(bins[k], abs(M))
        x *= 1.02
    pts = [(hi * (k + 0.5) / nbins, bins[k]) for k in range(nbins) if bins[k] >= 0]
    return pts


def uniaxial_capacity(b, h, bars, dia, n_target, about='x'):
    """The largest moment the section can carry at this axial load, read off the
    envelope and interpolated between the two bins either side."""
    pts = envelope(b, h, bars, dia, about)
    if not pts:
        return 0.0
    if n_target <= pts[0][0]:
        return pts[0][1]
    for i in range(len(pts) - 1):
        if pts[i][0] <= n_target <= pts[i + 1][0]:
            t = (n_target - pts[i][0]) / (pts[i + 1][0] - pts[i][0])
            return pts[i][1] + t * (pts[i + 1][1] - pts[i][1])
    return 0.0


def check(section_b, section_t, n_bars, dia, N, Mx, My, rot=90):
    """The row: axial, the two moments, both uniaxial capacities at this axial,
    the contour, the linear sum, and what would pass.

    [section_b] is the long dimension and [section_t] the short one, as his
    drawing gives them. [rot] says which global axis the long dimension lies
    along: 90 means along Y, so bending about X has the long dimension as its
    depth and is the strong direction; 0 means along X and about X is the weak
    one. The bar layout is the one on the column sheet: corners plus bars along
    the two long faces."""
    b, t = section_b, section_t
    bars = bar_positions(b, t, n_bars, dia)
    As = n_bars * math.pi * dia * dia / 4.0
    Nu = (0.35 * FCU * b * t + 0.67 * FY * As) / 1000.0
    # about='y' puts the long dimension b across the depth, so it is the strong
    # direction; about='x' has depth t and is the weak one
    m_depth_b = uniaxial_capacity(b, t, bars, dia, N, 'y')
    m_depth_t = uniaxial_capacity(b, t, bars, dia, N, 'x')
    if rot == 90:
        # the long dimension lies along Y, so bending about X is the strong one
        Mux, Muy = m_depth_b, m_depth_t
    else:
        Mux, Muy = m_depth_t, m_depth_b
    a = 1.0 + (1.0 - min(1.0, N / Nu))
    tx = Mx / Mux if Mux > 0 else 9e9
    ty = My / Muy if Muy > 0 else 9e9
    contour = tx ** a + ty ** a
    linear = N / Nu + tx + ty
    return dict(b=b, t=t, n=n_bars, dia=dia, As=As, Nu=Nu, N=N, Mx=Mx, My=My,
                Mux=Mux, Muy=Muy, alpha=a, tx=tx, ty=ty,
                contour=contour, linear=linear, passes=contour <= 1.0)


if __name__ == '__main__':
    # a closed-form-ish check: a 600x300 with 8T22 at zero moment
    r = check(600, 300, 8, 22, 500, 0, 0)
    print({k: (round(v, 3) if isinstance(v, float) else v) for k, v in r.items()})
