# Flat slab: the whole-floor plate, as it is being built

## Why this exists

The equivalent frame needs a frame line, and his columns are not on one: the
nearest columns to the x = 61.95 line sit 0.55 m and 1.05 m off it, and two
grouping tolerances produced an 11.80 m span and then a 15.87 m span that are
not in his drawing. A tolerance engine that forces an irregular layout into a
regular method is not a model. So the floor is solved as a plate, which does not
care where the columns are.

## The equation

Kirchhoff plate, one field w over the whole floor:

    D * grad4 w = q        D = E t^3 / (12 (1 - nu^2))

- E = 25 GPa, t = 0.200 m, nu = 0.2 (concrete), q = 10.90 kN/m2 (ECP 203).
- nu is printed on the sheet: the numbers are meaningless without it.

## Domain

- A uniform grid on the outline's bounding box.
- A node is live when it is inside his 16-vertex outline and outside the five
  openings. His perimeter and his openings are both FREE edges, and the
  openings must come out of the same integral, not be given a supported edge.
- The 29 columns are point supports: w = 0 over the column footprint.

## Why the energy assembly and not a ghost row

The 13-point stencil for grad4 w carries no Poisson ratio. A ghost row written
against it can only impose the nu = 0 free-edge conditions, and the equilibrium
test would still pass because equilibrium only asks that the load reach the
supports. A gate that cannot see the error is worse than no gate.

Energy form, which carries nu and makes a free edge natural:

    Pi = (D/2) * int [ (w_xx + w_yy)^2 - 2(1-nu)(w_xx w_yy - w_xy^2) ] dA
         - int q w dA

Discretise per cell (four corners A, B, C, D at h spacing), with
w_xx = (-wA + wB - wC + wD)/h^2, w_yy = (-wA - wB + wC + wD)/h^2,
w_xy = (wA - wB - wC + wD)/h^2.

A cell whose four corners are not all live contributes nothing: that is the free
edge, and the corner condition falls out of the same sum instead of needing two
relations patched together.

Gradient at a node = sum over the cells touching it of (d e/d w_k) * h^2.
The equation at a node is linear in w_k with the neighbours held, so the
diagonal is (g(1) - g(0)) and the node is updated by Gauss-Seidel/SOR with
w_k = (q h^2 - g(0)) / (g(1) - g(0)).

## The three checks, all of which must pass together

1. **Assembly.** A simply supported square plate through this assembly must
   reproduce the Navier closed form already used to validate the old solver
   (w -0.19 %, Mx -1.21 % at 0.50 m, converging at 0.25 m). This proves the
   assembly, not just the boundary condition.
2. **Free edge.** A free-edge rectangle must approach the same interior moment
   as the same bay surrounded by a much larger plate.
3. **Equilibrium on his drawing.** Sum of the reactions at the 29 column
   supports must equal q times the live area, and must go to 1.000 and STAY
   there as the mesh refines.

## State, 12:17

- Masked domain, point supports and the plain grad4 stencil are in
  (`solveFloorPlate`). Equilibrium on his geometry: ratio 0.687 at h = 0.40 and
  0.826 at h = 0.30. It fails, and the failure is the supported-edge treatment
  of dead nodes: 31 % of the load is lost at h = 0.40.
- Nothing downstream of this may be reported until check 3 passes.
- The deflection figure 3.49 mm from the simply supported bay is NOT a flat slab
  deflection and must not be quoted as one.
