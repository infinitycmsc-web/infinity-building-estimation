import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

double segDist(double px, double py, double ax, double ay, double bx, double by) {
  final dx = bx - ax, dy = by - ay;
  final l2 = dx * dx + dy * dy;
  var t = l2 == 0 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / l2;
  t = t.clamp(0.0, 1.0);
  return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('what each unsupported end touches', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final settledOf = <int, String>{for (final r in rows) r.index: (r.settled ? r.caseName : 'UNSETTLED: ${r.reason}')};
    for (final r in rows) {
      if (r.settled) continue;
      final m = r.member;
      for (final end in [0, 1]) {
        final ex = end == 0 ? m.x1 : m.x2, ey = end == 0 ? m.y1 : m.y2;
        final t = end == 0 ? 0.0 : m.length;
        if (r.supportTs.any((v) => (v - t).abs() < 0.01)) continue;
        // nearest member line within 0.35 m
        final hits = <String>[];
        for (final o in rows) {
          if (o.index == r.index) continue;
          final om = o.member;
          final d = segDist(ex, ey, om.x1, om.y1, om.x2, om.y2);
          if (d <= 0.35) {
            final ends = (math.sqrt(math.pow(om.x1 - ex, 2) + math.pow(om.y1 - ey, 2)) <= 0.35 ||
                    math.sqrt(math.pow(om.x2 - ex, 2) + math.pow(om.y2 - ey, 2)) <= 0.35)
                ? 'at its end'
                : 'along its length';
            hits.add('M${o.index} d=${d.toStringAsFixed(2)} $ends [${settledOf[o.index]}]');
          }
        }
        // nearest 20 cm outline
        var d20 = 99.0;
        for (final s in rep.slabs) {
          if (s.thickness < 0.18 || s.pts.length < 3) continue;
          for (var i = 0, j = s.pts.length - 1; i < s.pts.length; j = i++) {
            final d = segDist(ex, ey, s.pts[j][0], s.pts[j][1], s.pts[i][0], s.pts[i][1]);
            if (d < d20) d20 = d;
          }
        }
        print('M${r.index} end (${ex.toStringAsFixed(2)},${ey.toStringAsFixed(2)}) d20cm=${d20.toStringAsFixed(2)} '
            'contacts: ${hits.isEmpty ? "nothing within 0.35 m" : hits.join(" | ")}');
      }
    }
  });
}
