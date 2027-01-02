# -*- coding: utf-8 -*-
"""Draw the edge beams his plan shows but his DXF does not carry.

He circled the whole perimeter of the right block and said the beams are there.
His file has no beam line east of x 38.08, so the plate's edge is drawn only as a
slab outline. This writes a copy of his DXF with a beam line along every long
edge of that outline, on the 0b25 layer so the width comes from the layer name
exactly as it does for the other twelve 250 mm beams.

Rules, all his own:
  * the outline is the 0s20 panel with no beam inside it - the plate, not the
    left block, which is drawn on the same layer;
  * an edge shorter than 1.0 m gets nothing, because his drawing treats a stub
    under 2 m as carrying no mark and the stepped south edge has 0.6 m returns;
  * a beam line is placed 0.05 m inside the edge, which is where his own edge
    beams sit relative to his slab outline on the left block (25.18 against
    25.13, 38.08 against 38.13);
  * an edge that already has a beam within 0.5 m is left alone.
"""
import json, math, os, sys
import ezdxf

SRC = sys.argv[1] if len(sys.argv) > 1 else '/workspace/fixtures/plan3-33487b67-d51fa36d.dxf'
OUTDXF = sys.argv[2] if len(sys.argv) > 2 else '/tmp/w3b/plan_with_edges.dxf'
REPORT = sys.argv[3] if len(sys.argv) > 3 else '/tmp/w3b/plate_edge_beams.json'
BEAM_LAYERS = ('0b12', '0b25')
EDGE_LAYER = '0b25'          # his 250 mm beam layer
MIN_EDGE = 1.00              # metres; his drawing carries no mark on a stub under 2 m
OFFSET = 0.05                # metres, inside his outline
NEAR = 0.5                   # metres, a beam this close already covers the edge
COL_NEAR = 0.35              # metres, an edge beam needs a column this close somewhere on it

doc = ezdxf.readfile(SRC)
msp = doc.modelspace()

beams = []
for e in msp:
    if e.dxftype() == 'LINE' and e.dxf.layer in BEAM_LAYERS:
        beams.append((e.dxf.start.x, e.dxf.start.y, e.dxf.end.x, e.dxf.end.y))

columns = [(e.dxf.center.x, e.dxf.center.y) for e in msp.query('CIRCLE')]
# 0cols are polylines, not circles: take the centre of every closed polyline on it
columns = []
for e in msp.query('LWPOLYLINE[layer=="0cols"]'):
    pts = [(p[0], p[1]) for p in e.get_points()]
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    columns.append(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2))

panels = []
for e in msp.query('LWPOLYLINE[layer=="0s20"]'):
    panels.append([(p[0], p[1]) for p in e.get_points()])

def inPoly(x, y, poly):
    ins = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]; x2, y2 = poly[(i + 1) % n]
        if (y1 > y) != (y2 > y):
            xin = x1 + (y - y1) * (x2 - x1) / (y2 - y1)
            if x < xin:
                ins = not ins
    return ins

def dist_point_seg(px, py, x1, y1, x2, y2):
    dx, dy = x2 - x1, y2 - y1
    L2 = dx * dx + dy * dy
    t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / L2))
    return math.hypot(px - (x1 + t * dx), py - (y1 + t * dy))

def beam_dist(px, py):
    return min(dist_point_seg(px, py, *b) for b in beams) if beams else 1e9

# the plate: the 0s20 panel with no beam inside it
plate = None
for p in panels:
    inside = 0
    for b in beams:
        mx, my = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
        if inPoly(mx, my, p):
            inside += 1
    if inside == 0:
        plate = p
if plate is None:
    print('no plate panel found - nothing written'); sys.exit(1)

added, skipped = [], []
for i in range(len(plate)):
    a = plate[i]; b = plate[(i + 1) % len(plate)]
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    if L < 1e-6:
        continue
    mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
    covered = beam_dist(mx, my) <= NEAR
    rec = dict(x1=round(a[0], 3), y1=round(a[1], 3), x2=round(b[0], 3), y2=round(b[1], 3),
               length=round(L, 3))
    if covered:
        rec['action'] = 'already has a beam'
        skipped.append(rec); continue
    if L < MIN_EDGE:
        rec['action'] = 'too short for a beam (under %.1f m)' % MIN_EDGE
        skipped.append(rec); continue
    # an edge beam has to land on a column somewhere, or it is a member with
    # nothing under it - name that, do not draw it
    nearest = min((dist_point_seg(cx, cy, a[0], a[1], b[0], b[1]) for cx, cy in columns), default=1e9)
    if nearest > COL_NEAR:
        rec['action'] = ('no column within %.2f m of this edge (nearest %.2f m): '
                         'left out, it would be a beam with nothing under it' % (COL_NEAR, nearest))
        rec['nearest_column_m'] = round(nearest, 3)
        skipped.append(rec); continue
    ux, uy = (b[0] - a[0]) / L, (b[1] - a[1]) / L
    nx, ny = -uy, ux
    for s in (1, -1):
        px, py = mx + s * nx * OFFSET, my + s * ny * OFFSET
        if inPoly(px, py, plate):
            break
    x1, y1 = a[0] + s * nx * OFFSET, a[1] + s * ny * OFFSET
    x2, y2 = b[0] + s * nx * OFFSET, b[1] + s * ny * OFFSET
    msp.add_line((x1, y1), (x2, y2), dxfattribs={'layer': EDGE_LAYER})
    beams.append((x1, y1, x2, y2))
    rec.update(action='beam added', layer=EDGE_LAYER, width=250,
               added=[round(x1, 3), round(y1, 3), round(x2, 3), round(y2, 3)])
    added.append(rec)

os.makedirs(os.path.dirname(OUTDXF), exist_ok=True)
doc.saveas(OUTDXF)
os.makedirs(os.path.dirname(REPORT), exist_ok=True)
json.dump(dict(source=SRC, out=OUTDXF, plate_pts=len(plate), added=added, skipped=skipped),
          open(REPORT, 'w'), indent=1)
print('plate outline %d points; added %d edge beams, skipped %d edges' % (len(plate), len(added), len(skipped)))
for r in added:
    print('  + beam %.2f m  (%.2f,%.2f)-(%.2f,%.2f)' % (r['length'], r['x1'], r['y1'], r['x2'], r['y2']))
for r in skipped:
    print('  - %.2f m  %s' % (r['length'], r['action']))
print('written', OUTDXF)
