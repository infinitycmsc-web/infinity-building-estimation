# -*- coding: utf-8 -*-
"""One materials basis for the whole group.

Ahmed's voice note gave the materials: fcu 25, steel B500. The design stress is
B500 over the partial factor, 500 / 1.15 = 434.8 N/mm2, and every sheet prints it
as 435. The parent fixed this as the single basis for the whole set on 2 Jan: no
sheet may print 400, 350 or 348 anywhere.

This module exists because the basis was scattered - slab_design.py had 400,
flat_slab.py and column_check.py had 350, raft_ddm.py and the app had 400 - so a
sheet could print a number derived from a different basis than the line above it.
Import FY from here; never type a steel stress into a design module again.
"""
import math

FCU = 25.0                      # N/mm2, C25
STEEL = 500.0                   # B500 characteristic
GAMMA_S = 1.15
FY = STEEL / GAMMA_S            # 434.8, printed as 435
FY_PRINT = 435

# bond: fbd = 0.30 sqrt(fcu), the repo's rule; NOT verified against a clause, and
# every sheet that uses it says so.
FBD = 0.30 * math.sqrt(FCU)
