import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the drawing against the sheet, member by member', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    final designed = {for (final g in frame) g.index};
    final members = buildBeamMembers(rep).members;
    print('members in the drawing ${rows.length}, on the sheet ${frame.length}, not on the sheet ${rows.length - frame.length}');
    // the building outline
    var minx = 1e9, maxx = -1e9, miny = 1e9, maxy = -1e9;
    for (final s in rep.slabs) {
      for (final p in s.pts) {
        minx = math.min(minx, p[0]); maxx = math.max(maxx, p[0]);
        miny = math.min(miny, p[1]); maxy = math.max(maxy, p[1]);
      }
    }
    double voidDist(double x, double y) {
      var best = 1e9;
      for (final v in rep.voids) {
        for (var i = 0; i < v.pts.length; i++) {
          final j = (i + 1) % v.pts.length;
          best = math.min(best, _seg(x, y, v.pts[i][0], v.pts[i][1], v.pts[j][0], v.pts[j][1]));
        }
      }
      return best;
    }
    print('voids ${rep.voids.length}, stairs ${rep.stairs.length}');
    for (final r in rows) {
      final m = r.member;
      final on = designed.contains(r.index);
      if (on) continue;
      final mx = (m.x1 + m.x2) / 2, my = (m.y1 + m.y2) / 2;
      final edge = math.min(math.min(mx - minx, maxx - mx), math.min(my - miny, maxy - my));
      final vd = voidDist(mx, my);
      var stair = 1e9;
      for (final s in rep.stairs) {
        stair = math.min(stair, math.min((mx - s.x0).abs() + (my - s.y0).abs(), (mx - s.x1).abs() + (my - s.y1).abs()));
      }
      print('B${r.index + 1} len ${m.length.toStringAsFixed(2)} at ${m.x1.toStringAsFixed(2)},${m.y1.toStringAsFixed(2)}->${m.x2.toStringAsFixed(2)},${m.y2.toStringAsFixed(2)}  '
          'case ${r.caseName}  supports ${r.supportTs.length} (${r.endsKind})  '
          'to edge ${edge.toStringAsFixed(2)} m, to a void ${vd.toStringAsFixed(2)} m, stairs ${rep.stairs.length}  '
          'why: ${r.reason}');
    }
    // B2 in detail
    final b2 = rows.firstWhere((r) => r.index == 1);
    final m2 = b2.member;
    print('B2: ${m2.x1},${m2.y1} -> ${m2.x2},${m2.y2} length ${m2.length}, case ${b2.caseName}, supports ${b2.supportTs} ${b2.supportKinds}');
    for (final c in rep.columns) {
      final d = _seg(c.cx, c.cy, m2.x1, m2.y1, m2.x2, m2.y2);
      if (d < 0.6) print('  column at ${c.cx.toStringAsFixed(2)},${c.cy.toStringAsFixed(2)} ${(c.w * 1000).round()}x${(c.h * 1000).round()} is ${d.toStringAsFixed(3)} m off the B2 line');
    }
    for (final r in rows) {
      if (r.index == 1) continue;
      final o = r.member;
      final d1 = _seg(o.x1, o.y1, m2.x1, m2.y1, m2.x2, m2.y2);
      final d2 = _seg(o.x2, o.y2, m2.x1, m2.y1, m2.x2, m2.y2);
      if (d1 < 3.0 || d2 < 3.0) {
        print('  member B${r.index + 1} ${o.x1.toStringAsFixed(2)},${o.y1.toStringAsFixed(2)}->${o.x2.toStringAsFixed(2)},${o.y2.toStringAsFixed(2)} '
            'ends ${d1.toStringAsFixed(2)}/${d2.toStringAsFixed(2)} m from the B2 line, collinear ${_collinear(m2, o)}');
      }
    }
    final g2 = frame.firstWhere((f) => f.index == 1);
    print('B2 as the sheet has it: span ${g2.span.toStringAsFixed(2)} w ${g2.wLine.toStringAsFixed(1)} '
        'M+ ${g2.mPos.toStringAsFixed(1)} M- ${g2.mNeg.toStringAsFixed(1)} As ${g2.asBottom.toStringAsFixed(0)}/${g2.asTop.toStringAsFixed(0)} '
        'bars ${g2.barsBottom}/${g2.barsTop}');
  }, timeout: const Timeout(Duration(minutes: 6)));
}

double _seg(double px, double py, double ax, double ay, double bx, double by) {
  final dx = bx - ax, dy = by - ay;
  final l2 = dx * dx + dy * dy;
  if (l2 < 1e-12) return math.sqrt(math.pow(px - ax, 2) + math.pow(py - ay, 2));
  var t = ((px - ax) * dx + (py - ay) * dy) / l2;
  t = t.clamp(0.0, 1.0);
  return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
}

bool _collinear(BeamMember a, BeamMember b) {
  final ux = (a.x2 - a.x1) / a.length, uy = (a.y2 - a.y1) / a.length;
  final vx = (b.x2 - b.x1) / b.length, vy = (b.y2 - b.y1) / b.length;
  final dot = (ux * vx + uy * vy).abs();
  if (dot < 0.999) return false;
  final nx = -uy, ny = ux;
  return ((b.x1 - a.x1) * nx + (b.y1 - a.y1) * ny).abs() < 0.30;
}
