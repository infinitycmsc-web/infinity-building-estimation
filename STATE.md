# STATE — INFINITY building estimation

Read this file and the repo. Nothing else is required to continue.

## Done (on main, verified)
- DXF reader: columns by geometry (any closed polyline in the column size range counts,
  whatever layer it is on; layer reported as `off_layer`), de-duplicated by coordinate;
  axes, beams, slabs, voids, walls, stairs, 2D cluster splitting, units cross-checked
  against geometry. On `structural (1).dxf`: 29 columns, 2 shear walls (0.20 x 2.90),
  143 beams / 359.1 m, 2 stair flights.
- Slab thicknesses per region from layer name (0s12 / 0s14 / 0s20), then assumed from the
  adjacent bay, then raised by the engine, then engineer override. Each carries its source.
- Analysis engine (Python `struct/analysis.py` and the Dart port): DL/LL per use type,
  7 combinations, governing case, panel and beam moments with position-aware coefficients,
  beam depth from span L/10–L/12 with auto-raise, steel design that REFUSES K > 0.156
  instead of clamping, bays from beams, tributary widths.
- Lateral engine (`struct/lateral.py`): ECP 201 equivalent static seismic, wind, the
  9-floor rule (above 9 floors seismic automatic, at 9 or fewer only if switched on, wind
  always), each case carrying its reason, plus a check that refuses equivalent static when
  T > 2.0 s or H > 60 m and asks for response-spectrum analysis.
- Shop package: 7-sheet DXF, 4 PDFs (ECP/ACI x flat/solid), per-type footing cards,
  one Arabic preliminary-results line on every sheet.
- Android app: plan template, DXF analyser, BBS, DXF export, analysis engine ported.

## Half-built
- Lateral block is not in the app UI yet (engine only).
- Shear walls are parsed but not yet in the lateral stiffness system or their own design.
- Stairs are detected and reported, not yet drawn on the sheets.
- Openings: read from `0voids` if present, not yet markable by the user in the app.
- The app does not yet run the analysis by default on the user's `structural (1).dxf`.

## Open parameters (blocking real numbers)
1. FLOOR COUNT — unknown. Blocks base shear, storey drift, wall design and the 9-floor rule.
2. ECP 201 zone / soil / R — currently zone 3, soil C, R = 5 (Cairo defaults, not confirmed).
3. Wind height factor — currently Ce = 1 + 0.05H (linear stand-in, NOT the code table).
4. Beam widths in `structural (1).dxf` — layer carries no width; needs his input or an
   app field. 55 of 150 segments pair into edges giving 0.10–0.40 m.
5. Slab thickness for the 0s20 region does not reach the big 12.5 x 9.6 bay (8% coverage);
   thickness must be inherited from `plan3.dxf` by position with coverage shown.
6. Stair flight width: drawing says 0.90 each, 2.10 overall with a 0.30 gap — confirm.

## Exact next step
Put the lateral block in the app: floors input, use-type selector, code parameter panel
showing which cases ran and why, shear walls in the lateral system in both directions with
drift check, and the lateral results on the sheets. Until parameters 1–3 are confirmed the
block shows cases and reasons but marks the numbers as pending those inputs.

## Rules that do not change
- Never invent coefficients that contradict his numbers.
- Generated details are preliminary; he is engineer of record. One Arabic line on every
  exported sheet: النتائج مبدئية وللمراجعة، والتصميم النهائي مسؤولية مهندس إنشائي
- No paid dependency or licence without telling him first.
- DXF and PDF only; DWG is not promised.
- GitHub upload: commit, then wait 5–12 s and read the repo page for the commit link.
  Reading too early is what made earlier pushes look lost.
