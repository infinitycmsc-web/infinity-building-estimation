# Plate and the chain behind it: state at 13:17, 31 Dec 2026

## What is proved

- 12-DOF rectangle element (w, w_x, w_y per corner), ACM shape functions, assembled
  from the bending energy with nu = 0.2, solved by conjugate gradient. No SOR.
- Check 1: 6 m square, simply supported, closed form 3.304 mm.
  3.395 mm at 6x6 cells, 3.328 mm at 12x12. Converging.
- Check 2: one free edge, three supported. 9.635 mm and 9.684 mm against 3.395 and
  3.328 supported. Free edge is natural in the energy form; no ghost rows needed.
- Check 3, his flat slab floor (window 45..70 / -5..35, 13.00 x 24.15, 29 columns,
  5 openings): equilibrium exact at both meshes (2899 = 2899 at h 0.5,
  2914 = 2914 at h 0.4), deflection 3.98 and 5.16 mm, load 2914 kN against the
  independent tributary 2918 kN - 0.14 per cent.
- Units: one convention. q in N/m2, E in Pa, D in N.m. Moments come out in N.m/m
  and are divided by 1000 before they are reported as kN.m/m.

## What is not proved

- Coverage is 85 per cent of the bounding box, 88 to 89 per cent of the outline.
  Boundary cells are carried, not clipped. The missing strip is the ragged
  perimeter edge, which matters for edge moments and not for interior columns.
- The peak moment is a point-support singularity and grows with refinement
  (22 to 34 kN.m/m). It is never a design value.
- Short-direction averaged Mx is small (1 to 4 kN.m/m) and noisy (24 to 38 per cent
  between meshes). The long-direction My converges: six of seven columns within
  10 per cent, one at 16.

## The rule the moment is used under

Average over a fixed physical radius: half the column's larger side plus 0.50 m,
identical at every mesh. Design on the averaged My from the finer mesh, take Mx at
the larger of the two meshes, and print on the row: the radius, both mesh values,
and which pair was used.

## What the chain still needs

1. Column sections: axial + the averaged moment above + slenderness, ten floors,
   per floor group. The existing `designFlatColumns` is axial only and must not be
   used to size a column without the moment.
2. Footing service loads: axial + moment, unfactored, per column, as a function of
   q_allow. q_allow has not been given by Ahmed; the function takes it as an
   argument and the row says the argument is missing.
3. Beam support moments: the closed distribution (143.88 m2 against 143.89,
   load 1568 kN against 1568) gives the loads; the frame is the check.

## Numbers that must not be printed again

- 276.57 m2 solid slab (two floors added together). Correct: 143.89 m2 covered.
- 159.23 m2 (overlapping outlines). 15.10 m2 of it was double counted.
- Any plate peak moment as a design value.
- 0.818 mm or 4.44 mm deflections from the old floor solver: it carried q in kN/m2
  with E in Pa, so every deflection was 1000 times small and its equilibrium 1.000
  was two errors cancelling.
