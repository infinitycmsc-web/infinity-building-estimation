# Flat slab: the whole-floor plate, as it is being built

## Correction to an earlier version of this note

An earlier version said the 13-point stencil cannot carry a free edge because
grad4 w has no Poisson ratio in it, and that the energy form was therefore
required. The premise is right and the conclusion was wrong.

D = E t^3 / (12 (1 - nu^2)) carries nu, and the biharmonic operator does not.
That is correct, not a deficiency. What carries nu is the BOUNDARY CONDITION and
the moment recovery, not the stencil:

    w_nn + nu w_tt = 0
    w_nnn + (2 - nu) w_ntt = 0

are finite-difference equations at the edge node, involving the ghost values
outside it, with nu as a coefficient. They are solved alongside the interior,
which stays nu-free because it should be. Nothing about the stencil forces
nu = 0.

An energy assembly with one unknown per node was built on the wrong conclusion
and failed its own check: 0.073 mm at h = 0.50 and 0.018 mm at h = 0.25 against
a Navier reference of 1.594 mm, stiffening under refinement. That is a locking
element, not a boundary condition error. The energy route with a 12-DOF
rectangle (w, w_x, w_y at each corner) or a DKT triangle is the fallback if the
ghost rows do not converge - it is not the first route.

## The route

1. The finite-difference biharmonic solver already validated against the Navier
   closed form: w -0.19 %, Mx -1.21 % at h = 0.50, converging at 0.25. It is the
   only validated solver in the project and it is kept.
2. Masked domain and point supports, as built: live nodes inside his 16-vertex
   outline and outside the five openings; w = 0 over each column footprint.
   Equilibrium closed at 1.000 once dead nodes stopped being treated as a
   supported edge.
3. Free edges as ghost-node equations with nu = 0.2, both conditions, and the
   corner with both at once. This is the piece that is actually missing.
4. Moment recovery with nu in it:
   Mx = -D (w_xx + nu w_yy), My = -D (w_yy + nu w_xx), Mxy = -D (1 - nu) w_xy.
   nu = 0.2 is printed on every sheet that carries a moment.

## The three checks, all of which must pass together

1. Assembly: a simply supported square against the Navier closed form.
2. Free edge: a free-edge rectangle against the same bay inside a much larger
   plate.
3. Equilibrium on his drawing: the sum of the reactions at the 29 columns
   equals q times the live area, going to 1.000 and staying there as the mesh
   refines.

## State, 12:20

- Solid slab floor: 25 panels analysed, delivered, accepted.
- Beam sheet: 40 beams, agreeing with the column sheet to 0.000 kN.m, top steel
  on every row, zeros printed as 0.0. Delivered and accepted.
- Flat slab axial: nearest-column areas, gate closed - areas 267.69 against
  267.74 m2 (the 0.02 % is the quadrature grid), loads 2918 against 2918 kN.
  Column sheet delivered, sorted tightest first: C29 30x50 at 14.6 storeys,
  69 % used at 10 floors, is the tightest.
- Flat slab moment: BLOCKED on the free edge. No column moment, no plate-versus
  frame percentage, until checks 1 to 3 pass together.
- The 3.49 mm deflection from a simply supported bay is NOT a flat slab
  deflection and must not be quoted as one.

## Column sections are per floor group, not per building

His columns change section with height, one section every two floors, with the
basement and the ground in ONE group:

    basement+ground / 1+2 / 3+4 / 5+6 / 7+8 / 9+10

Each group carries only the floors above it. The ground group carries ten floors
above it, 1+2 carries nine, 4+5 carries six, 8+9 carries two, the tenth carries
its own. The section steps down as the building rises.

Rules that follow, and they are not optional:

1. The storey count is not a single input. It is the cumulative floors above the
   group the column sits in, one number per group, from one list, read once.
2. The axial load per group is the group's tributary load times the floors above
   it, PLUS the flat slab's own load at the level being analysed. What is above
   the group and the floor being designed are not the same thing.
3. Each group's section is checked with its own moment, its own slenderness
   ratio and its own reinforcement. No interpolation between groups. A smaller
   section higher up is a different design, not a saving.

The section steps down by 10 cm per group on the side that is NOT the long axis:
a 30 x 120 becomes 30 x 110, then 30 x 100. Both the group list and the step are
inputs, not constants.

The step is his arrangement and the design must confirm it, not assume it. Each
group gets its own section from axial plus moment plus slenderness, and the
sheet shows the stepped section beside the required one: bigger than required is
fine and says so, below the requirement is the finding and names the group and
the floor where it stops being enough.

Open question with him: which floor of the building the flat slab in plan3.dxf
is - top floor or a typical intermediate one. That decides how many floors sit
above each group. Until he answers, the grouping is machinery only and no group
section is printed.
