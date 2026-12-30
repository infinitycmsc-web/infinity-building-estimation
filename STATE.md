# INFINITY — work state

Updated: 2026-12-30 ~01:10 (Africa/Cairo). Written so a successor agent can continue from this file plus the repo.

## What the product is
Building estimation for the Egyptian market: web calculator + Android app (Flutter, `main.dart` at repo root, the workflow copies it to `lib/`). Structural engineer owner (Ahmed Abdullah) is the engineer of record; drawings are generated, he reviews and signs.

## Done
- Cost/quantity calculator live: element-based quantities, Egyptian prices with source + date, PDF and Excel reports.
- Single bar-schedule engine (`sched.py` logic, ported to Dart as `Bbs`/`buildBbs`): steel, concrete, BBS rows, totals reconcile with quantities.
- DXF analyser (Python `dxf.py`, Dart `DxfPage`): reads his office layers (0cols/0b25/0b12/0s12/0s14/0s20/0voids/0wall), dedupes duplicate entities, splits a drawing that holds the plan twice, detects units that disagree with the geometry, counts columns, axes, slabs, beams, voids.
- Footing size limited by clear spacing (two types when the grid is tight): F1 1.80 / F2 1.20 on his 15x10 sample.
- DXF writer (Python `export.py`) producing a 7-sheet package: footing+column plan, footing details with L-bars, column plan+schedule, slab reinforcement plan, 1:10 sections, bar bending schedule, general notes. Round-trips through the same parser. ASCII text only (R12 DXF has no reliable Arabic codepage).
- Load/analysis engine started (`struct/analysis.py`): dead load (self weight + finishes 1.5 + partitions 1.0 + ceiling 0.3), live load by use type (residential 2.00 / administrative 2.50 / commercial 3.00, editable), wind parameter, seven ECP/ACI combinations, governing = 1.4D+1.6L, and reinforcement designed from moments (K, z, As, minimum steel, bar spacing).
- Model extractor for his real file (`dxf/model.py`): 29 columns with drawn sizes, slabs, beams, voids, walls, block splitting.

## Correctness fixes applied to the analysis engine (2026-12-30, after review)
- `design_steel` no longer caps K. Above K = 0.156 it returns `inadequate=True`, `As=None` and `d_required`, so the caller must raise the depth or add compression steel. The app must show this as a warning, never as a number.
- `beam_moments` takes the span's end condition: interior (+wL2/16, -wL2/12), end_span (+wL2/14, -wL2/10), simply (+wL2/8, no support moment), cantilever (-wL2/2). `beam_condition()` infers interior/end_span/simply from whether another beam meets each end; cantilevers are never inferred. Anything unclassified is designed as end_span and listed in `unclassified`.
- `panel_moments` takes the panel position: interior 0.75/1.00, edge 0.85/0.75, corner 1.00/0.50 of the simple-span moment, and returns the factors used.
- Every PDF sheet ends with the single Arabic line: النتائج مبدئية وللمراجعة، والتصميم النهائي مسؤولية مهندس إنشائي, with the assumptions beside it. Every DXF sheet carries the same line in English, because R12 DXF cannot carry Arabic; the Arabic stays in the PDF set.
- The app itself shows only the inadequate-section warnings, no disclaimers.

## Half-built / known broken
- **Slab bays**: `grid_from_beams()` (orthogonal grid) returns ~0 cells on his file and is superseded by `bays_from_beams()`, a flood fill between the rasterised beam lines. With the perimeter taken from the column bounding box it finds 18 bays, 231 m2. Without an outline the regions leak outside the building, because his file's perimeter is not a closed boundary (only 2 lines on 0wall). The outline is currently the column bounding box, which is a guess: the app must let him confirm or draw the perimeter.
- The beam lines are single centrelines, not edge pairs: `pair_edges()` finds 0 pairs, which is correct for this file but should stay for files that do draw edges.
- Beam tributary width comes from the bays either side (`tributary_widths`): 47 of his 53 beams get one, median 3.65 m, max 8.0 m; the 6 with none are listed, never defaulted.
- **The floor is the union of the bays, not a perimeter.** The engineer's rule (2026-12-30): every region between the beams is a slab, each region carries the thickness of the layer it came from (0s12 = 12 cm, 0s14 = 14 cm, 0s20 = 20 cm), boundary bays close against the edge beams, and the totals are the sum over regions. `bays_from_beams(..., outline=<beam bounding box>)` implements that: 19 bays, 222.3 m2. `bay_thickness()` assigns each bay the thickness covering most of it and returns a coverage fraction; 8 of 19 bays are covered under 30% by any slab layer and are flagged uncertain rather than given a number. `analyse_panels` designs each region at its own thickness and lists the bays with no thickness at all (5 of 19) instead of defaulting them.
- Settled by the engineer (2026-12-30): the big 12.5 x 9.6 m bay takes 20 cm; the 0s20 polygon stays where it is at 20 cm; the ~21 m2 with no slab layer takes the adjacent bay's thickness and is labelled assumed. `finalise_thicknesses()` implements all three and labels every bay: source = layer / assumed / raised / engineer. On his file: 13 from layer, 5 assumed, 1 fixed by the engineer at 20 cm (the engine would ask 22 under the corner-panel check, and the record says so). Totals: 19 bays, 222.3 m2, slab concrete 35.31 m3 per floor.
- Annotated plan image for him: /downloads/bays-annotated.png (bays coloured by source, 0s20 outlined, the big bay marked).
- `analyse_plan(model, ...)` is now the single entry point and it wires the whole chain: bays -> tributary widths -> slab design -> beam design, returning the loads, every assumption and every warning. On his file: 18 bays 231 m2, 6 beams with no adjacent bay listed, governing 1.4D+1.6L = 12.02 kN/m2, 1 slab bay inadequate at 14 cm, 17 of 53 beams raised, worst beam 5.99 m span with M+ 507 kN.m needing h = 1.10 m and 1799 mm2. `perimeter_source` says in words whether the boundary came from the caller or from the column outline guess.
- Still not in Dart: none of `analyse_plan` exists in the app yet. The app must show that it closed the perimeter itself, let him redraw or edit it, and mark openings.
- Beam tributary width comes from the bays either side (`tributary_widths`): 47 of his 53 beams get one, median 3.65 m, max 8.0 m; the 6 with none are listed, never defaulted.
- **The floor is the union of the bays, not a perimeter.** The engineer's rule (2026-12-30): every region between the beams is a slab, each region carries the thickness of the layer it came from (0s12 = 12 cm, 0s14 = 14 cm, 0s20 = 20 cm), boundary bays close against the edge beams, and the totals are the sum over regions. `bays_from_beams(..., outline=<beam bounding box>)` implements that: 19 bays, 222.3 m2. `bay_thickness()` assigns each bay the thickness covering most of it and returns a coverage fraction; 8 of 19 bays are covered under 30% by any slab layer and are flagged uncertain rather than given a number. `analyse_panels` designs each region at its own thickness and lists the bays with no thickness at all (5 of 19) instead of defaulting them.
- Settled by the engineer (2026-12-30): the big 12.5 x 9.6 m bay takes 20 cm; the 0s20 polygon stays where it is at 20 cm; the ~21 m2 with no slab layer takes the adjacent bay's thickness and is labelled assumed. `finalise_thicknesses()` implements all three and labels every bay: source = layer / assumed / raised / engineer. On his file: 13 from layer, 5 assumed, 1 fixed by the engineer at 20 cm (the engine would ask 22 under the corner-panel check, and the record says so). Totals: 19 bays, 222.3 m2, slab concrete 35.31 m3 per floor.
- Annotated plan image for him: /downloads/bays-annotated.png (bays coloured by source, 0s20 outlined, the big bay marked).
- `analyse_plan(model, ...)` is now the single entry point and it wires the whole chain: bays -> tributary widths -> slab design -> beam design, returning the loads, every assumption and every warning. On his file: 18 bays 231 m2, 6 beams with no adjacent bay listed, governing 1.4D+1.6L = 12.02 kN/m2, 1 slab bay inadequate at 14 cm, 17 of 53 beams raised, worst beam 5.99 m span with M+ 507 kN.m needing h = 1.10 m and 1799 mm2. `perimeter_source` says in words whether the boundary came from the caller or from the column outline guess.
- Still not in Dart: none of `analyse_plan` exists in the app yet. The app must show that it closed the perimeter itself, let him redraw or edit it, and mark openings.
- **The 0s20 outline is NOT the building perimeter.** Closing it (engine closes the open path by joining the last point to the first) gives a 117.3 m2 polygon spanning 13.0 x 11.6 m, which is 42% of the 284.8 m2 floor measured from the column outline (12.70 x 22.42 m). It is one large panel over the lower part of the plan, not the boundary. Using it as the slab boundary drops more than half the building. `bays_from_beams` therefore accepts either a bbox (current default: column outline, 18 bays 231 m2) or a real perimeter polygon; when he supplies or confirms a perimeter, pass it as a polygon. Closing 0s20 is still worth doing as a panel, not as the perimeter.
- His file has no closed building outline at all: 2 lines on 0wall, no axis lines, no text. The perimeter has to come from him or from the column outline, and that choice must be shown on screen.
- Beam depth is now derived per span (L/10 to L/12, rounded up in 5 cm steps) and raised automatically when the section is inadequate: 11 of his 53 beams were raised at C25/B400, 8 at C35/B500. `beam_h` can be passed to override.
- Concrete and steel grades are selectors: C20/C25/C30/C35 and B400/B500, feeding fcu and fy in the design.
- On his plan the largest bay, 13.0 x 10.2 m, is inadequate at a 14 cm slab (K = 0.38, needs d = 170 mm, about a 20 cm slab). The engine refuses it and reports the required depth instead of printing steel.
- The 7 sheets are still generated from the built-in 15x10 sample model, NOT from his plan. He rejected them for exactly that reason. They must be rebuilt on the parsed model.
- Dart side: DXF analyser, BBS, plan template, 4 tabs, and a DXF export button are written but **never compiled successfully**. CI runs #24, #25 failed on compile errors (fixed each time); #26 was still running at the time of writing. Do not claim the app builds until a run is green.
- The four PDF sets in the repo/chat were regenerated once with spacing-limited footings (ECP flat 19,569 kg / 197.11 m3), but they are still on the sample model.

## Open parameters still missing from him (do not invent)
1. Number of floors and storey height.
2. Beam depths (his layer names give widths only: b12 = 12 cm, b25 = 25 cm).
3. Concrete and steel grade (currently assumed C25/30 and B400D, stated as assumptions).
4. Whether the big 0s20 panel is a void or a slab that should be closed (it is drawn open, so its area cannot be measured).
5. Whether to keep the left block of the duplicated drawing (the file holds the building twice, 14 m apart).
6. Which axis reading he wants: 6 x 11 from the long wall lines, or 9 x 7 counting beam lines as axes. The file has no axis lines or text at all.
7. Use type per project is now answered (residential/administrative/commercial selector), live load still editable.

## Next step, in order
1. Bays are found (18 bays, 231 m2) but the perimeter is the column bounding box, which is a guess. Next: let the user confirm or draw the perimeter, then give every beam its tributary width from the bays either side of it (replace the 3.0 m placeholder). Until that is done the beam moments are indicative only.
2. Run slab + beam design on those real panels and write the results into the BBS, replacing the ratio-based steel.
3. Rebuild the 7 DXF sheets on the parsed model (real 29 columns, real sizes, real beams, real voids, real panels), and state every missing input as a parameter at the top of the sheet.
4. Port `analysis.py` + the load table + use-type selector into Dart, keep the numbers identical to the Python engine.
5. Push and get a green CI run, then hand the APK link to him.

## Repo facts
- Repo: infinitycmsc-web/infinity-building-estimation (public), default branch `main`.
- `main.dart` lives at repo ROOT; `.github/workflows/build-apk.yml` copies it into `lib/` and builds the APK + web preview.
- Root `pubspec.yaml` needs `file_picker: ^8.1.2` (added; it was missing and broke the build).
- Upload path: github.com/<owner>/<repo>/upload/main, choose file, commit summary, commit.
