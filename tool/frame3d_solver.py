import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
# -*- coding: utf-8 -*-
"""A 3D frame element and solver, small enough to read and checked against
closed forms before it is used on the building."""
import math
import numpy as np

def elem_stiffness(ea, gj, iy, iz, L):
    """12x12 local stiffness, the standard beam-column matrix.
    Local axes: x along the member, y and z the two perpendicular ones."""
    k = np.zeros((12, 12))
    a = ea / L
    k[0, 0] = k[6, 6] = a
    k[0, 6] = k[6, 0] = -a
    # bending in the local x-y plane (about z)
    b = 12 * iz / L**3
    c = 6 * iz / L**2
    d = 4 * iz / L
    e = 2 * iz / L
    for (i, j, v) in [(1, 1, b), (1, 5, c), (1, 7, -b), (1, 11, c),
                      (5, 1, c), (5, 5, d), (5, 7, -c), (5, 11, e),
                      (7, 1, -b), (7, 5, -c), (7, 7, b), (7, 11, -c),
                      (11, 1, c), (11, 5, e), (11, 7, -c), (11, 11, d)]:
        k[i, j] = v
    # bending in the local x-z plane (about y)
    b = 12 * iy / L**3
    c = 6 * iy / L**2
    d = 4 * iy / L
    e = 2 * iy / L
    for (i, j, v) in [(2, 2, b), (2, 4, -c), (2, 8, -b), (2, 10, -c),
                      (4, 2, -c), (4, 4, d), (4, 8, c), (4, 10, e),
                      (8, 2, -b), (8, 4, c), (8, 8, b), (8, 10, c),
                      (10, 2, -c), (10, 4, e), (10, 8, c), (10, 10, d)]:
        k[i, j] = v
    # torsion
    t = gj / L
    k[3, 3] = k[9, 9] = t
    k[3, 9] = k[9, 3] = -t
    return k

def axes(p, q):
    """Local axes for a member from p to q. e3 is 'up' for a beam and global X
    for a column; e2 completes the right-handed set."""
    d = np.array(q, float) - np.array(p, float)
    L = float(np.linalg.norm(d))
    e1 = d / L
    ref = np.array([0.0, 0.0, 1.0]) if abs(e1[2]) < 0.5 else np.array([1.0, 0.0, 0.0])
    e3 = ref - e1 * float(np.dot(ref, e1))
    e3 /= np.linalg.norm(e3)
    e2 = np.cross(e3, e1)
    return e1, e2, e3, L

def T_of(e1, e2, e3):
    T = np.zeros((12, 12))
    R = np.array([e1, e2, e3])
    for i in range(4):
        T[3 * i:3 * i + 3, 3 * i:3 * i + 3] = R
    return T

def fef_local(wx, wy, wz, L):
    """Fixed-end forces for a uniform load in local x, y and z, on a member of
    length L. Sign convention matches the stiffness matrix above."""
    f = np.zeros(12)
    f[0] = -wx * L / 2; f[6] = -wx * L / 2
    # local y load: shears at 1 and 7, moments about z at 5 and 11
    f[1] = -wy * L / 2; f[7] = -wy * L / 2
    f[5] = -wy * L * L / 12; f[11] = wy * L * L / 12
    # local z load: shears at 2 and 8, moments about y at 4 and 10
    f[2] = -wz * L / 2; f[8] = -wz * L / 2
    f[4] = wz * L * L / 12; f[10] = -wz * L * L / 12
    return f

class Member:
    def __init__(self, ni, nj, ea, gj, iy, iz, w=(0.0, 0.0, 0.0), name=''):
        self.ni, self.nj = ni, nj
        self.ea, self.gj, self.iy, self.iz = ea, gj, iy, iz
        self.w = w          # global load per unit length, kN/m
        self.name = name

def solve(nodes, members, fixed, nodal=None):
    """nodes: list of (x,y,z). fixed: dict node -> set of restrained dof (0..5,
    ux uy uz rx ry rz). A node mapped to None is fully fixed.
    Returns displacements, and per-member end forces in local coordinates."""
    n = len(nodes)
    nd = 6 * n
    K = np.zeros((nd, nd))
    F = np.zeros(nd)
    cache = []
    for m in members:
        p, q = nodes[m.ni], nodes[m.nj]
        e1, e2, e3, L = axes(p, q)
        T = T_of(e1, e2, e3)
        kl = elem_stiffness(m.ea, m.gj, m.iy, m.iz, L)
        kg = T.T @ kl @ T
        gd = [6 * m.ni + i for i in range(6)] + [6 * m.nj + i for i in range(6)]
        K[np.ix_(gd, gd)] += kg
        wg = np.array(m.w, float)
        R = np.array([e1, e2, e3])
        wl = R @ wg
        fl = fef_local(wl[0], wl[1], wl[2], L)
        fg = T.T @ fl
        F[gd] += fg
        cache.append((m, T, kl, fl, gd, L))
    held = set()
    for nidx, dofs in fixed.items():
        for k in (range(6) if dofs is None else dofs):
            held.add(6 * nidx + k)
    for nidx, val in (nodal or {}).items():
        # a vertical point load, given positive downward
        if isinstance(val, (tuple, list)):
            F[6 * nidx + 0] += val[0]
            F[6 * nidx + 1] += val[1]
            F[6 * nidx + 2] += val[2]
        else:
            # F holds the fixed-end forces, and the applied load is -F, so a
            # downward point load enters F as a positive vertical force
            F[6 * nidx + 2] += val
    free = [i for i in range(nd) if i not in held]
    Kr = K[np.ix_(free, free)]
    Fr = F[free]
    d = np.zeros(nd)
    d[free] = np.linalg.solve(Kr, -Fr)
    ends = []
    for (m, T, kl, fl, gd, L) in cache:
        dl = T @ d[gd]
        f = kl @ dl + fl
        ends.append(dict(name=m.name, L=L, f=f, ni=m.ni, nj=m.nj))
    return d, ends, K, F
