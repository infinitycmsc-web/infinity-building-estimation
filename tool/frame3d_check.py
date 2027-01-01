import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
# -*- coding: utf-8 -*-
"""The 3D frame element against closed-form answers, before it is used on the
building. Run: python3 tool/frame3d_check.py"""
import sys, os, math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from frame3d_solver import Member, solve

E, G = 22000000.0, 8800000.0
def sec(w, h):
    return dict(ea=E*w*h, iy=E*w*h**3/12, iz=E*h*w**3/12,
                j=(1/3)*min(w,h)**3*max(w,h)*(1-0.63*min(w,h)/max(w,h)))

def report(name, got, want, tol=0.01):
    ok = abs(got-want) <= tol*max(1.0, abs(want))
    print(f'{name:52s} got {got:12.6f}   want {want:12.6f}   {"ok" if ok else "MISMATCH"}')
    return ok

allok = True
s = sec(0.25, 0.5)
# 1 simply supported, UDL 20 down, L 6
d, ends, K, F = solve([(0,0,0),(6,0,0)],
                      [Member(0,1,s['ea'],G*s['j'],s['iy'],s['iz'],w=(0,0,-20),name='b')],
                      {0:{0,1,2,3},1:{1,2}})
f = ends[0]['f']
V, Mmid = f[2], f[2]*3 - 20*9/2
allok &= report('simply supported: end shear wL/2', V, 60)
allok &= report('simply supported: midspan moment wL2/8', Mmid, 20*36/8)
# 2 fixed-fixed
d, ends, K, F = solve([(0,0,0),(6,0,0)],
                      [Member(0,1,s['ea'],G*s['j'],s['iy'],s['iz'],w=(0,0,-20),name='b')],
                      {0:None,1:None})
f = ends[0]['f']
allok &= report('fixed-fixed: end moment wL2/12', abs(f[4]), 20*36/12)
# 3 cantilever
d, ends, K, F = solve([(0,0,0),(6,0,0)],
                      [Member(0,1,s['ea'],G*s['j'],s['iy'],s['iz'],w=(0,0,-20),name='b')],
                      {0:None})
f = ends[0]['f']
allok &= report('cantilever: base moment wL2/2', abs(f[4]), 20*36/2)
allok &= report('cantilever: tip deflection wL4/8EI', abs(d[6+2]), 20*6**4/(8*s['iy']))
# 4 portal frame, fixed bases, UDL on the beam: the closed form the 2D test uses
L, H, w = 6.0, 3.0, 20.0
c = sec(0.25, 0.5)
kb, kc = c['iy']/L, c['iy']/H
theta = (w*L*L/12)/(2*kb + 4*kc)
nodes = [(0,0,-H),(0,0,0),(L,0,0),(L,0,-H)]
# the closed form assumes axially rigid members, so the axial area is made large
mem = [Member(0,1,c['ea']*1000,G*c['j'],c['iy'],c['iz'],name='c1'),
       Member(1,2,c['ea']*1000,G*c['j'],c['iy'],c['iz'],w=(0,0,-w),name='bm'),
       Member(2,3,c['ea']*1000,G*c['j'],c['iy'],c['iz'],name='c2')]
d, ends, K, F = solve(nodes, mem, {0:None,3:None})
allok &= report('portal: joint rotation theta', abs(d[6*1+4]), theta)
allok &= report('portal: column top moment 4 kc theta', abs(ends[0]['f'][10]), 4*kc*theta)
allok &= report('portal: column base moment 2 kc theta', abs(ends[0]['f'][4]), 2*kc*theta)
# 5 a 3D case: the same beam with a lateral load, both bending branches
d, ends, K, F = solve([(0,0,0),(6,0,0)],
                      [Member(0,1,s['ea'],G*s['j'],s['iy'],s['iz'],w=(0,0,-20),name='b')],
                      {0:None})
d, ends, K, F = solve([(0,0,0),(6,0,0)],
                      [Member(0,1,s['ea'],G*s['j'],s['iy'],s['iz'],name='b')],
                      {0:None}, nodal={1: (0.0, 20.0, 0.0)})
allok &= report('3D cantilever, lateral point load PL3/3EIz', abs(d[6+1]), 20*6**3/(3*s['iz']))
# 6 axial: a column with a point load at the top
col = sec(0.3, 0.6)
d, ends, K, F = solve([(0,0,0),(0,0,3)],
                      [Member(0,1,col['ea'],G*col['j'],col['iy'],col['iz'],name='c')],
                      {0:None}, nodal={1: 500.0})
allok &= report('column: shortening PL/EA', abs(d[6+2]), 500*3/col['ea'])
print('\nALL CHECKS PASS' if allok else '\nSOME CHECKS FAILED')
