# Rules the DXF reader applies

Each rule is about how Ahmed draws, not a patch for one member. A member the
rules cannot settle goes to the open list with its reason; nothing is guessed.

1. **Layers by his own names.** The reader takes the layer names as he uses them
   (BEAM, COL, BOT-RFT, RT, RIENF, ...) and never remaps, merges or renames one.
   A member's lines are recorded by their 1-based line number on that layer.
2. **A beam lies on one of the plan's own directions.** The directions are found
   from the BEAM layer itself (bucket every line's angle to the nearest degree,
   keep the buckets carrying at least three lines). On this plan they are 0, 90
   and 171 degrees. A line more than 5 degrees off all of them is a leader, a
   break line or a viewport edge: it is counted as a stray and is not a member.
3. **Collinear pieces join into one member.** Pieces on the same line join
   unless a column sits between them; a member is split where a column is, and
   only there. A gap with no column in it is bridged up to 2.00 m (the cap is a
   limit of the rule, not a measurement of his drawing); beyond that the pieces
   stay separate members.
4. **Two parallel lines are one beam.** A line with a parallel partner 0.06 to
   0.16 m away, at the same angle within 1 degree, covering at least half of the
   shorter line, is the second drawn edge of the same beam: one member along the
   midline, its width recorded as that offset. A line with no such partner is a
   single-line member.
5. **Duplicates count once.** The same line in the same place overlapping 70 per
   cent or more is one member.
6. **A column on the line is a support.** A column whose footprint touches a
   member's line is a support at that point, with the support type recorded as a
   column.
7. **A beam support counts only at an end, and only where it is carried.** A
   member's end landing on another member is a beam support only if that other
   member is itself carried by columns. No chaining past one step. Both ends on
   the same beam, or on a beam with no columns, leaves the member open and named.
8. **Nothing is assigned by default.** A member with no support, with one
   support, or with a case the drawing does not settle stays open with its reason
   printed beside it.

## What the slab regions are, and what they are not

A panel is the area his beams enclose (his words: a slab is what lies between the
four beams, solid slab system). The region finder walks the faces of the beam
graph, with every member end taken to the column centre it frames into, because a
panel's span is measured beam centreline to beam centreline.

On his plan that gives 11 regions covering 178 m2 of the 280 m2 floor. None of
them is a four-sided rectangle at a tolerance worth stating: the only four-sided
ones are two slivers of about 1.0 x 1.6 m where beams nearly meet. That is not a
closure artefact to be debugged away. His beams stop at columns and often do not
continue on the far side, so a beam inside a region is a slit rather than a
divider, and the faces come out with 7 to 48 sides. The irregularity is his
layout, and re-litigating it as a bug wastes the one thing we cannot get back.

## One file, two floors, two systems

plan3.dxf holds two drawings side by side, and Ahmed confirmed the reading: the
left one is the solid slab floor (slabs on 0s12 at 12 cm and 0s14 at 14 cm, tiled
with beams on 0b12 and 0b25), and the right one is a flat slab floor (a single
0s20 outline, 13.00 x 24.15 m, with the openings in it, and no beams).

How they are told apart, from what the drawing itself contains: a drawing with
slab outlines and more than a few beams is a solid slab; a drawing with slab
outlines and no beams is a flat slab. The file check names the system of every
drawing it finds, so a file that holds two floors cannot be analysed as one.

The flat slab drawing is parked as the first input to the flat slab engine, which
is named and unavailable. It needs the column strip and middle strip widths, the
moment split between them, a punching check at each column, and the drop or
capital if his drawing shows one.
