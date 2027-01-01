## Open at the top of the queue (1 Jan, evening)
- B2 reconciliation, app against frame. The app's continuous-beam solve (solveRun,
  lib/main.dart) records 69.7 kNm hogging on B2 where two spans 1.8 + 4.2 m at
  w = 10.93 kN/m and a 19.2 kN point load give about 18 kNm by hand. The frame gives
  42.0 kNm at the same support at 13.89 kN/m with B40 carried as a member. Not resolved:
  print the actual span list and fixity fed to solveRun for B2 from the run, read what
  it returns per support, and compare the frame's end moments on both members at that
  joint. No conclusion until that exists.
- Beam width: done and committed (bba50ba). 14 of 48 members widened, named on the
  sheet with drawn width, designed width and the area that forced it. beam_widths.json
  is the width table every tool reads.
- Determinism test tool/test_width_fixed_point.py: written, not yet run to completion
  (one frame3d + beam_schedule pass exceeds two minutes; three runs need a longer
  window). Run it before claiming the loop is proved.
- Not pushed: bba50ba and 893b5bf are local. Push needs the deploy key route.
- Then: flat slab reinforcement with the punching answer (drop / capital / shear links,
  costed, one picked), then the DXF writer carrying rebar as geometry, flat slab first.

# STATE — INFINITY building estimation

Read this file and the repo. Nothing else is required to continue.

## Architectural plan from a DWG export (in the working copy, not pushed yet)
- `dxfEntities(raw)`: a standalone DXF reader (LINE, LWPOLYLINE, TEXT, MTEXT, CIRCLE) that
  keeps raw entities, separate from `analyseDxf`. Reads the file as latin1: the Arabic text
  in his DWGs is legacy SHX byte-mapped, not UTF-8, and `readAsStringSync` throws on it.
- `dxfPlanBands(ents)`: floor bands on a sheet, clustered from the WALL lines' own y spread.
- `readArchPlan(ents, band)`: walls as the two faces the file draws, wall pairs by parallel
  faces 0.06-0.45 m apart, columns (COL), stairs (STAIR), axis bubbles (layers T/CIR: a
  CIRCLE with its TEXT) - a bubble beside the plan names a horizontal axis, one above or
  below names a vertical one; names sorted by position and de-duplicated.
- `archRooms(faces)`: room areas by 5 cm flood fill. Bridges are added for measurement only:
  free face ends within 0.60 m (corners) and collinear free ends up to 2.00 m (openings).
  Never drawn. On plan-slabs.dxf: ground 11 rooms / 183.4 m2, first 10 / 180.3, second 5 /
  118.1, roof 1 / 316.7.
- `buildArchPlanSheetPdf(plan, ...)`: A3 landscape, band x 26-248 y 60-279, panel x 256-402,
  scale fitted to the band (1:122 on this file), wall poche from the face pairs (22-30 cm
  dark, 12 cm light), columns lighter, stairs, openings as gaps, axis bubbles lettered A-I
  bottom-up (the file's own letters are SHX bytes and are never printed), dimension chains
  from the axis spacing, room-area table, title block with the DXF file name in PROJECT.
- Floors named by their order on the file: bottom GROUND FLOOR, then FIRST, SECOND, top ROOF.
- Tests: `test/arch_plan_test.dart` (reader numbers), `test/arch_plan_sheet_test.dart`
  (writes /tmp/plan-1..4.pdf).

## Done (on main, verified)
- DXF reader: columns by geometry (any closed polyline in the column size range counts,
  whatever layer it is on; layer reported), de-duplicated by coordinate; axes, beams,
  slabs, voids, walls, stairs, 2D cluster splitting, units cross-checked against geometry.
  On `structural (1).dxf`: 29 columns, 2 shear walls (0.20 x 2.90), 143 beams / 359.1 m,
  2 stair flights (Python engine; the Dart reader is the older one).
- Picker: no extension filter (FileType.any), then the app validates: AC10xx DWG stamp,
  .dwg extension, binary DXF, missing SECTION. Arabic messages, and a failed pick clears
  the previous plan.
- Slab thicknesses per region from layer name, then assumed from the adjacent bay, then
  raised by the engine, then engineer override. Each carries its source.
- Analysis engine (Python `struct/analysis.py`, Dart port in main.dart): DL/LL per use
  type, 7 combinations, governing case, panel and beam moments with position-aware
  coefficients, beam depth from span L/10-L/12 with auto-raise, steel design that REFUSES
  K > 0.156 instead of clamping, bays from beams, tributary widths.
- Lateral engine (`struct/lateral.py` and `LateralPage` in main.dart): ECP 201 (2012)
  equivalent static seismic with the full spectrum - S_e branches by T_B/T_C/T_D per soil
  class, eta, lambda = 0.85 when T1 <= 2*T_C and n > 2, code floor 0.2*a_g*gamma;
  F_b = gamma * lambda * S_d(T1) * W; storey forces from the model's real storey weights.
  9-floor rule: above 9 floors seismic enters automatically, at 9 or fewer only when
  switched on, wind always, each case carrying its reason. Equivalent static is refused
  when T1 > 2 s and the screen asks for response-spectrum analysis.
  On screen: floors, storey height, zone, soil, R and live share are editable with Cairo
  defaults labelled as defaults, and the formula prints with the substituted values.
- Shop package: 7-sheet DXF, 4 PDFs (ECP/ACI x flat/solid), per-type footing cards,
  one Arabic preliminary-results line on every sheet.
- Android app builds and ships: v1.0.44.

- Sheets from the parsed file (v1.0.47): `buildSheetsFromPlan` writes seven sheets on the
  geometry read from the DXF the user picks - his axes with bubbles, his columns, his
  beams, his slab panels, plus footing, column, beam and bar schedules and a notes sheet.
  `buildSheetsPdf` draws the SAME recorded entities as a 7-page A3 landscape vector PDF, so
  the DXF and the PDF cannot disagree. The DXF button shares both files at once.
  Footing sizes on sheet 2 are the column size x2 rounded up, labelled on the sheet as
  preliminary and not a soil design. Beam and slab reinforcement comes from `analysePlan`.

## Half-built
- The lateral screen builds but has NOT been inspected on a device yet.
- Shear walls are parsed in Python but not in the Dart reader, and not in the lateral
  stiffness system in either.
- Stairs are detected and reported, not drawn on the sheets.
- Openings: read from `0voids` if present, not yet markable by the user in the app.
- The app does not run the analysis by default on the user's `structural (1).dxf`.

## Open parameters (blocking real numbers)
1. FLOOR COUNT - the engineer has not answered; it is now a selector on screen instead of
   a question. Default 10, editable.
2. Zone / soil / R - on screen as editable parameters, Cairo defaults (zone 3 = 0.15g,
   soil C: S = 1.5, T_B = 0.10, T_C = 0.25, T_D = 1.2, R = 5). R for a dual system with
   the shear walls still needs computing and is the engineer's to confirm.
3. Wind height factor Ce = 1 + 0.05H is a labelled PLACEHOLDER, not the ECP exposure
   table. It must never print as a final pressure on a sheet.
4. Beam widths in `structural (1).dxf` - the layer carries no width; needs his input or an
   app field. 55 of 150 segments pair into edges giving 0.10-0.40 m.
5. Slab thickness for the 0s20 region does not reach the big 12.5 x 9.6 bay (8% coverage);
   thickness must be inherited from `plan3.dxf` by position with coverage shown.
6. Stair flight width: drawing says 0.90 each, 2.10 overall with a 0.30 gap - confirm.

## Exact next step
1. Check the sheets on a device: load `structural (1).dxf`, tap "الشيتات السبعة (DXF + PDF)",
   open both files. The PDF text goes through `canvas.drawString(font as dynamic, ...)` -
   it compiles and the build is green, but it has NOT been run, so confirm the text draws.
   If it throws, the catch shows "تعذر إنشاء الشيتات"; the DXF path is independent and works.
2. Then the shear walls in the lateral model: stiffness of the two 0.20 x 2.90 walls in both
directions, their share of the base shear, inter-storey drift check, and R shown as an
overridable parameter with a note that the code value depends on the system. Then run the
analysis by default on `structural (1).dxf`, then rebuild the seven sheets on that model.

## Rules that do not change
- Never invent coefficients that contradict his numbers.
- Generated details are preliminary; he is engineer of record. One Arabic line on every
  exported sheet: النتائج مبدئية وللمراجعة، والتصميم النهائي مسؤولية مهندس إنشائي
- No paid dependency or licence without telling him first.
- DXF and PDF only; DWG is not promised.
- GitHub upload: commit, then wait 5-12 s and read the repo page for the commit link.
  Reading too early is what made earlier pushes look lost.

## Reinforcement detailing (in progress)
- Settings carry the cover, lap (45 db), development (40 db), tie diameter and maximum, minimum steel, bar range, clear spacing and soil capacity; every one is visible and editable, nothing hardcoded on the sheets.
- Beam sections, beam elevations (one scale for the set, section beside, grouped by what is built), the Beams' Table schedule, and column sections are built. Column cells now say how far over the check they are and which 50 mm section passes, instead of a red cell.
- Detailing follows plan-details.dxf: bar marks as count-diameter-element-mark (2 13 -BM-B1), curtailment zones A/B/C at 0.05L, 0.125L, 0.40L, top bar band L/6 to L/4, lap greater of 12 db or 25 cm, top steel not less than 8 percent, spacing not more than 30 cm, 10 percent of bottom steel over the span.
- Outstanding: column detail sheet in the same convention (sections, splice at 50 percent, column schedule), footing details PDF, slab sections behind the structural type switch (solid first, waffle from his file), reinforcement plan.
- Two golden tests in settings_screen_test.dart fail only because no golden files are stored; they write /tmp/settings-screen*.png for inspection.

## DXF round trip (approved order, next runs)
Step 1 READER: per-member case assignment - endpoints, columns on the line, spans, and the
cantilever test (an end running past the last support). Report the count per case for his 131
beams before anything else. Where the file does not settle the case, say so and stop; never pick.
Step 2 DETAILING ENGINE: bars as data (mark, diameter, count, extent, lap, cut point) plus the
case rule values from the real Ln. Sheets and the writer both consume this.
Step 3 DXF WRITER: never modify his plan-details.dxf; write a NEW file beside it. Append only -
no renumbering, reordering, purging or rewriting of his entities, no change to the header or his
layers. New steel goes on his layers: BEAM, BOT-RFT, RIENF, RT, RFT, REINF, TEXT/TXT-MAIN, DIM.
Proof before reporting: reopen the written file, confirm his entity count and a sample of his
text are unchanged and our entities are present on the right layers. Report the numbers.
Also: his file already carries steel on BOT-RFT, RT and RIENF in places. Do not overwrite it
silently - list the members that already have steel and let him decide.
Step 4 SHEETS from the same data, case grammar, Arabic.

## Step 1 result: per-member case assignment (first pass)
148 lines on BEAM -> 88 collinear runs -> 69 members after dropping lines within 0.10 m of another.
Settled 25: simple 15, simple with cantilever 3, continuous 7, continuous with cantilever 0.
Open 44: one column only 22, no column but meets other beams 14, nothing meets the line 8.
OPEN QUESTION that decides the count: many members have a parallel partner 0.05-0.25 m away. Either
his BEAM layer draws each beam as its two edges, or the file carries duplicate lines. Until that is
settled the member count (69) is provisional and the earlier "131 beams" (one line = one beam) is wrong.
Supports are taken from columns only. Two beams crossing at the same level do not say which carries
the other, so crossings are counted in the reason text and never used as supports.

## Beam-on-beam junctions (his answer: NOT simple)
Simple = a beam between two columns, not connected to any other beams. So the 14 members that meet
other beams stay OPEN; they are never promoted to simple.
Evidence gathered from plan-details.dxf: no figure covers a beam framing into a beam (23 titled
figures checked: conventions 1-2..4-2, slabs 1-5..5-8, cantilevers 1-11/2-11, columns 1-13..6-13,
precast 5-17). "ثانوي" appears 10 times, always about secondary reinforcement, never a secondary
beam. Geometry: of 715 beam lines > 1 m, 509 have both ends landing exactly on another beam line
(median end-to-end distance 0.000 m) - his beams stop on the beam they meet, a T-junction, no detail
given. Open question for him: which case applies to those members.
Scope note: the reader takes the plan region by an x cut and finds 148 beam lines there; the layer
holds ~1185 lines in total, most of them in the detail bands. Quote 148 as "the plan's beams".

## The drawing DXF (model space, one layer per member type)
- `buildModelDxf(rep, rows, frame)` writes the floor as a drawing: COLUMNS, BEAMS,
  SLABS and FOOTINGS layers, model space in metres at 1:1, `$ACADVER AC1009` (R12,
  opens in any AutoCAD) and `$INSUNITS 6`. Footings: layer created, empty until the
  bearing capacity arrives. NOTES carries the title, the counts and the limits.
- Columns are emitted as the polylines the file draws, so shape and rotation survive
  (no bounding box). Slabs are their own outlines, mark at the polygon centroid.
  Beams are a band at the width the file carries - the layer's own width (0b25 =
  250 mm, 0b12 = 120 mm), then the pair offset, then the design width - with the
  mark and designed section written along the member.
- Marks are placed by search: full size, then 0.78 of it, and a mark that finds no
  free place is listed in `ModelDxf.crowded` rather than written on top of another.
- `checkModelDxf` reads the emitted text back with `dxfEntities` and measures:
  units code, column vertex deviation, beam axis deviation, one beam's span against
  its design span, its end against the nearest column centre and that column's face,
  and the extents against the file's. On plan3: 0.0005 mm columns, 0.0007 mm beams,
  B8 4.701 m drawn against 4.701 m designed, end 0.000 m off the column face,
  13.35 x 24.15 m against the file's 13.00 x 24.15 m (the width is text overhang).
  `docs/model_dxf_check.json` holds those numbers.
- `dxfEntities` now also reads legacy POLYLINE/VERTEX runs, not just LWPOLYLINE.

## Open defect: the beam width the drawing carries
- The file draws 40 of its 50 members on layer 0b12 (120 mm) and 10 on 0b25 (250 mm).
  `designBeamsFromCases` used `width = 0.25` for every member, so those 40 are
  designed on a section twice as wide as drawn. At the drawn width v roughly doubles:
  B6 goes from 0.608 to 1.268 N/mm2 against vc 0.653, still under vMax 2.857.
- `designBeamsFromCases` now takes `widthOf` so a caller can design at the drawn
  width. Running it that way: links stay at the 200 mm minimum on all 40 (the
  required spacing is about 476 mm at B6), no depth changes, 24 members drop from
  3T12 to 2T12 because the 0.25 % b d minimum falls with b, and the steel falls from
  0.84 t to 0.75 t. Not shipped: `_barChoice` has no width fit check, and 2T20 in a
  120 mm beam needs 136 mm of width. The sheet stays at 250 mm until that check
  exists and the correction is agreed.

## The bar fit check, and what a 120 mm beam can hold
- `barsInOneLayer`, `maxBarDiaForWidth`, `asInOneLayer`, `barArrangement`,
  `minWidthForSteel`, `twoLayerDepth`, `beamBarFit`, `designBeamsInWidth` in main.dart.
  Rules: clear width = b - 2 cover - 2 link; clear spacing between bars in one layer =
  max(25 mm, bar diameter). Clause numbers not verified; the rule and value are printed.
- At 120 mm with the design's 40 mm cover and 8 mm links the clear width is 24 mm:
  one bar per layer of any diameter, and no diameter leaves room for two. At 25 mm
  cover with 6 mm links it is 58 mm: 2T12 or 2T16 side by side.
- The delivered sheet's arrangement fits its own drawn width on 9 of the 40 members.
  Even on the 250 mm layer B4's 5T12 needs 160 mm of clear width against 154.
- With the layer capacity as the constraint: 40 mm cover -> 30 of 40 in two stacked
  layers, steel 0.77 t, B6 needs 450 mm deep (400 is not enough once the second layer
  shortens the lever arm), highest v 1.21. 25 mm cover with 6 mm links -> 39 of 40 in
  one layer, steel 0.66 t, highest v 1.34. Every member passes both ways.
- One layer for every member at 40 mm cover needs 200 mm of width.
- `docs/BAR_FIT.md` holds the tables. The delivered sheet and drawing are unchanged;
  `designBeamsFromCases` defaults still reproduce 0.84 t exactly.

## Grid, dimensions and depth on the drawing
- `buildModelDxf` now writes AXIS (dashed, cyan) and DIM (magenta) layers: a line through
  each axis position and a measured chain of distances along the bottom and up the left
  side, with the overall one chain further out. On plan3: 3.00/3.16/1.14/1.55/1.05/2.80 =
  12.70 across and 0.91/1.07/1.43/1.57/2.45/0.90/1.65/3.86/2.94/5.28 = 22.07 up.
- **plan3 carries no axis names at all**: the file has no TEXT and no CIRCLE entity, so
  there are no bubbles to read. The grid lines are drawn where his columns sit and are
  left unnamed, and the notes say so. `structural (1).dxf` does have bubbles, but it is a
  different drawing (columns at 21.98-34.98 x 7.31-30.31 against plan3's 25.13-38.13 x
  5.40-28.35) and its horizontal names are SHX bytes that read as [ ] , ' ; > - only the
  numbers 2 to 14 read. Naming plan3's grid needs a clean file or his word for 1..7 / A..K.
- `beamClearance` and `maxBeamDepth` check a beam's depth against a floor-to-floor: h is
  the whole depth from the top of the slab, so clear = floor-to-floor - h, before finishes.
  His file carries no levels, so the check is a function of a number only he has.
- `tool/render_dxf.py` draws the emitted DXF with matplotlib at the text's own height, so a
  preview shows what AutoCAD will show. (ezdxf's own renderer inflates text; use it only
  for the audit, not for judging legibility.)

## Clear height under the beams
- Depths on plan3 are 400 to 500 mm. At a 2.80 m floor-to-floor the clear under the deepest
  is 2.30 m; at 3.00 it is 2.50 m. The 450 mm beam (B6 in the 120 case) stops leaving 2.20 m
  clear below a 2.65 m floor-to-floor, and a 500 mm member below 2.70 m.
- Nothing in his file contradicts the depths: it draws no ceiling, no levels and no depths.

## The continuity list, settled
- **The marks were off by one.** `assignBeamCases` numbers its rows 1..50 while the member
  list is 0-based, so every sheet mark read `B${index + 1}` and ran B2..B51: there was no
  B1, and a neighbour named in one place was a different member from the same name in
  another. Fixed: the mark is now the member's own position, B1..B50, and the neighbour
  names in the continuity list agree with the row names. Anything quoted from before this
  fix carries a mark one higher than the member it describes.
- A support station beyond the drawn end is not a support on that member: stations are
  clamped to the member's length before they are counted.
- A support on a beam is measured to that beam's face (centreline distance minus half its
  width), not to its centreline, because his beams stop at the face of what they meet.
- The list settles at **107 support points: 41 continuous, 60 simple, 6 free**. There is no
  fourth state left: an end that lands on nothing is a free end, recorded as such with the
  measurement, never guessed into a support.
- The six free ends, measured: B2 end 31.171,15.821 (nearest column centre 1.969 m, nearest
  beam centreline 1.400 m); B8 start 33.475,17.935 (1.905 m, 0.476 m); B9 start
  33.475,15.829 (1.754 m, 1.407 m); B37 end 31.171,17.517 (2.505 m, 0.894 m); B38 start
  31.171,18.411 (1.960 m, 0.894 m); B38 end 33.475,18.411 (1.466 m, 0.476 m). None of the
  six reaches another member's face or a column; they stop in space.
- Still open and only his word settles them: B30, B40 and B51 continuity (the three the
  parent is asking him about). The list carries what the drawing shows; it does not invent
  a continuity his drawing does not draw.

## The six "free ends" were the stair well, and the reader was blind to walls
- Read straight out of the file with a parser that does not touch the app: the plan holds
  157 entities, and the layer counts are exactly 0cols 60, 0b12 41, 0b25 12, 0wall 4,
  0s12 16, 0s14 11, 0s20 2, 0voids 11. The reader reports the same 157 and the same eight
  counts, with nothing unread. It is not losing entities.
- There is a floor opening at 31.171..33.475 x 15.821..18.411 (2.304 x 2.590 m): the stair
  well. Its left and right sides are two of the four 0wall lines. All six ends that the
  continuity list called free land on that boundary at 0.000 m from a wall line, or on the
  beam that frames it: B3 and B38 stop on the west wall, B10 and B9 start on the east wall,
  B39 spans wall to wall. There is no cantilever in his plan.
- The defect was the support test, not the drawing: it knew columns and beams and had no
  wall in the model at all, even though the 0wall layer was counted. `DxfReport.walls` now
  carries the wall segments and `wallDistance` is the test. With it the continuity list
  settles at **41 continuous, 66 simple, 0 free**.
- Correction to an earlier claim: the 50 members are not fragments. `mergeBeamMembers`
  joins collinear pieces across a crossing and refuses to join across a column, so a member
  is a span between supports. Every gap between drawn pieces on this plan contains a
  column (verified at 29.027, 31.776 and 34.126 on the y = 19.815 beam, all 0.8x0.3 or
  0.3x1.2), so the splits are span boundaries and the count stands.
- The file also carries a second copy of the plan shifted 26.77 m to the right, on 0voids
  and 0wall only. The reader keeps 6 of the 11 void polylines and drops that copy.

## The load total did not reconcile, and why
- The footing table's column axials summed to 6,118 kN for ten floors against a plate total of
  28.99 MN. Cause: the column tributary was half of the *nearest* grid gap in each direction, and
  on his grid (x axes at 25.28, 28.28, 31.43, 32.58, 34.13, 35.18, 37.98 - gaps of 1.15 and
  1.05 m) that collapses to a fraction of a bay. Fixed: `tribWidth` takes half the gap on each
  side and adds them, with the missing side at the edge of the plan taken as the same half-gap.
- Even fixed, the 31 column tributaries add to 138.8 m2 of the 280.3 m2 footprint - half the
  floor. A tributary method gives the unoccupied bays to nobody. So the sum of column axials is
  the weight of the half of the floor that frames directly into a column, NOT the building.
- The building: 2,504 kN slab and live + 273 kN beams + 815 kN columns = 3,592 kN a floor,
  35,916 kN for ten floors, 12.8 kN/m2 a floor. Plate-only is 2,899 kN a floor (28.99 MN at ten).
- At 156.9 kPa (his 1.6 kg/cm2): 228.9 m2 needed against the 280.3 m2 footprint = 82 per cent
  on the full total, 66 per cent on plate-only. Either way it is a raft.
- The raft: 13.00 x 22.95 = 298.4 m2 at the column extents, average 120.4 kPa (77 per cent of
  allowable). Load centre is 0.16 m and 0.67 m from the area centre, inside the kern (2.17 and
  3.83 m), so the whole raft stays in compression; the worst edge is 150.1 kPa = 96 per cent,
  and the edge governs, not the average.
- Thickness: punching at C31 (1150x1100, 1,776 kN service scaled from its tributary by 2.15,
  2,664 kN factored) gives d = 600 mm, h = 700 mm. The edge cantilever is 0.15 m, 1.4 kNm/m,
  not governing.
- Steel: strip method on a rigid raft, widest bay 5.28 m, M = 419.5 kNm/m, As = 2,232 mm2/m at
  d = 600. A soil-spring analysis has not been done and the sheet says so.

## C30 and C31 are not columns (settled by raw DXF parse)

`0cols` holds 60 closed polylines. Two of them are the same 0.300 x 0.600
rectangle drawn twice, one millimetre apart, at 37.976/37.977, 11.274. Thirty
of the sixty sit in the real plan; the other thirty are the copy shifted
26.77 m right. So the plan has 29 columns.

C30 (34.674, 26.419, 1.008 x 1.202) and C31 (31.433, 13.870, 1.083 x 1.103)
are closed polylines on **layer 0s12**, the slab layer. They are not on 0cols
at all. The reader takes any closed polyline in the column size range whatever
layer it is on, which is how they entered as columns.

C17 (34.676, 26.792, 1.100 x 0.469) and C19 (32.577, 14.322, 1.300 x 0.300) are
separate 0cols rectangles. C30 and C31 are not second representations of them:
different layer, different size, different centroid, and the drawn boxes do not
nest (C30's box spans y 25.82..27.02 while C17 sits at y 26.56..27.03, and C31
sits beside C19, not around it).

Removed in `tool/frame3d.py` as `PHANTOM`. Frame now: 29 columns, 1020 members,
applied 47,067.2 kN against reactions 47,067.2, out of balance 1.6e-10.

## B14 was dropped by a station-matching bug, now fixed

B14 is a real beam on layer 0b12, 3.99 m long at x 36.983 from y 15.83 to 19.81,
supported by B10 at its south end and B21 at its north end - a secondary beam
spanning between two beams, which is a normal member.

It never reached the frame. The projection step matched a beam-supported end to
the split it had registered by comparing STATION NUMBERS, and stations are
measured along different members: B14's south end (station 0) matched the split
it had put 3.51 m along B10 because B14's own end sat at station 3.986, so both
ends collapsed onto one node, the member became zero length and turned into a
point load. Matching is now by distance from the end it belongs to (0.05 m), and
B14 is a member at every storey: 3.99 m, M 20.0 kNm, depth 350 against 400 drawn,
clear 2.45 m, v 0.38, links 200.

The schedule now carries 47 rows for 47 members. Three of his 50 beam marks still
have no row - B39, B50, B51 - and all three are LINES ON LAYER 0b12, not polygon
edges: B50 and B51 are the left edges of the same two rectangles that produced
C30 and C31, and B39 lies on the stair well edge. They have no support at either
end, so they are not members. The reader was already layer-gated for beams (`_isBeamLayer` cannot match 0s12
or 0voids), so slab and void edges never become beams. It was NOT layer-gated
for columns: any column-shaped closed polyline became a column wherever it was
drawn, which is how C30 and C31 got in. That is now fixed in lib/main.dart - a
column-shaped rectangle on a slab layer is recorded as slab geometry and named
in `unread` instead of becoming a column - and test/reader_layer_gate_test.dart
holds the rule. On the fixture the reader now reports 29 columns, and the two
rectangles appear in unread as "slab layer 0s12: 1.01 x 1.20 at 34.67,26.42 is
slab geometry, not a column".

## What the DXF button does today

`buildSheetsFromPlan` in lib/main.dart (`const total = 7`) builds seven sheets in
Dart from the app's own simplified design. None of it comes from the analysis in
tool/ (frame3d, beam_schedule, beam_rebar, column_check, flat_slab,
flat_punching, raft_loads, raft_ddm, slab_design), which is Python and produced
every sheet delivered so far.

The two artifacts the Python chain reads are both written by the app's own
reader, through two dump tests, not by a separate Python reader:
test/dump_plan_geometry_test.dart writes docs/plan_geometry.json and
test/continuity_list_test.dart writes docs/continuity_list.json. So the app can
already produce everything the chain needs; what is missing is the call.

The wiring, in order:
1. In the app, run the same two dumps from the DXF the user picked (not from a
   fixture path) and keep the two JSONs in memory.
2. POST them to /api/analyse-dxf on the FastAPI service in main.py, which runs
   the chain in a temp directory and returns the JSON plus the rendered sheets.
3. Render what comes back instead of buildSheetsFromPlan.

None of this is started: the button still calls buildSheetsFromPlan.
