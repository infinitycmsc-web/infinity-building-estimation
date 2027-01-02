# -*- coding: utf-8 -*-
"""Every code constant the analysis uses, in one place.

WHY THIS FILE EXISTS
The punching coefficient used to be written out in four tools, one of them with
the concrete strength typed in as a literal, so a reader of the code (or his copy
of the code, with a different coefficient) had to hunt for it. It lives here now:
change PUNCH_COEFF and every punching verdict in the repo - the raft sheet, the
flat slab sheet, the API run - moves together.

WHAT IS VERIFIED AND WHAT IS NOT
The numbers below are the repo's own reading of ECP 203. The clause numbers are
NOT verified against a copy of the code, so none is printed on a sheet; the rule
and its value are printed instead. If his copy gives a different coefficient,
this is the one edit.

  punching:  q = PUNCH_COEFF * sqrt(fcu / GAMMA_C)   on the perimeter at d/2
             from the column face, 0.653 N/mm2 at fcu 25, gamma 1.5
  beam shear: q_cu = SHEAR_COEFF * sqrt(fcu)         0.80 N/mm2 at fcu 25
"""
import math

FCU = 25.0          # N/mm2, the concrete every sheet in this repo is designed to
GAMMA_C = 1.5       # concrete partial factor

# ECP 203 punching. Clause text not verified; value as the repo has always used it.
PUNCH_COEFF = 0.16

# ECP 203 beam shear, concrete alone. Clause text not verified.
SHEAR_COEFF = 0.16

# ECP 203 upper limits, also unverified clause text, printed as rules not clauses.
PUNCH_VMAX_COEFF = 0.70
STEEL_FY = 434.8    # N/mm2, B500 over 1.15 - see tool/basis.py
STEEL_GAMMA_S = 1.15
CONCRETE_E_COEFF = 4400.0   # E = 4400 sqrt(fcu), N/mm2


def punch_stress(fcu=FCU, gamma=GAMMA_C):
    """Punching shear capacity as a stress, N/mm2."""
    return PUNCH_COEFF * math.sqrt(fcu / gamma)


def punch_vmax(fcu=FCU, gamma=GAMMA_C):
    """Upper limit on punching shear stress, N/mm2."""
    return PUNCH_VMAX_COEFF * math.sqrt(fcu / gamma)


def shear_stress(fcu=FCU):
    """Concrete-alone shear capacity of a beam, N/mm2."""
    return SHEAR_COEFF * math.sqrt(fcu)
