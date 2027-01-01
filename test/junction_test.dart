import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('who lands on whom', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final members = buildBeamMembers(rep).members;
    final frame = designBeamsFromCases(rep, rows);
    final byIndex = {for (final g in frame) g.index: g};
    double dist(double px, double py, double ax, double ay, double bx, double by) {
      final dx = bx - ax, dy = by - ay;
      final l2 = dx * dx + dy * dy;
      if (l2 < 1e-12) return math.sqrt(math.pow(px - ax, 2) + math.pow(py - ay, 2));
      var t = ((px - ax) * dx + (py - ay) * dy) / l2;
      t = t.clamp(0.0, 1.0);
      return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
    }
    bool columnAt(double x, double y) {
      for (final c in rep.columns) {
        if (math.sqrt(math.pow(c.cx - x, 2) + math.pow(c.cy - y, 2)) < 0.9) return true;
      }
      return false;
    }
    final landings = <String>[];
    for (final r in rows) {
      final m = r.member;
      final ends = [
        ['start', m.x1, m.y1],
        ['end', m.x2, m.y2],
      ];
      for (final e in ends) {
        final x = e[1] as double, y = e[2] as double;
        if (columnAt(x, y)) continue;
        var bestD = double.infinity;
        var bestK = -1;
        var bestT = 0.0;
        for (var k = 0; k < members.length; k++) {
          if (k == r.index - 1) continue;
          final o = members[k];
          final d = dist(x, y, o.x1, o.y1, o.x2, o.y2);
          if (d < bestD) {
            bestD = d;
            bestK = k;
            final ux = (o.x2 - o.x1) / o.length, uy = (o.y2 - o.y1) / o.length;
            bestT = (x - o.x1) * ux + (y - o.y1) * uy;
          }
        }
        if (bestK >= 0 && bestD <= 0.30) {
          landings.add('B${r.index} ${e[0]} lands on M${bestK + 1} (B${bestK + 1}) at ${bestT.toStringAsFixed(2)} m of '
              '${members[bestK].length.toStringAsFixed(2)} m, off by ${bestD.toStringAsFixed(3)} m, '
              'carrier case ${rows[bestK].caseName}');
        } else {
          landings.add('B${r.index} ${e[0]} lands on nothing within 0.30 m (nearest ${bestD.toStringAsFixed(2)} m)');
        }
      }
    }
    for (final l in landings) {
      print(l);
    }
    print('total landings on a beam: ${landings.where((l) => l.contains("lands on M")).length}');
    print('total landings on nothing: ${landings.where((l) => l.contains("lands on nothing")).length}');
    // carriers, with the reactions they receive
    final carriers = <int, List<String>>{};
    for (final r in rows) {
      final m = r.member;
      for (final e in [[m.x1, m.y1], [m.x2, m.y2]]) {
        if (columnAt(e[0], e[1])) continue;
        var bestD = double.infinity, bestK = -1, bestT = 0.0;
        for (var k = 0; k < members.length; k++) {
          if (k == r.index - 1) continue;
          final o = members[k];
          final d = dist(e[0], e[1], o.x1, o.y1, o.x2, o.y2);
          if (d < bestD) {
            bestD = d; bestK = k;
            final ux = (o.x2 - o.x1) / o.length, uy = (o.y2 - o.y1) / o.length;
            bestT = (e[0] - o.x1) * ux + (e[1] - o.y1) * uy;
          }
        }
        if (bestK < 0 || bestD > 0.30) continue;
        final g = byIndex[r.index];
        final w = g?.wLine ?? (10.90 * tributaryWidth(members, r.member));
        final reaction = w * m.length / 2;
        carriers.putIfAbsent(bestK + 1, () => []).add(
            'P ${reaction.toStringAsFixed(1)} kN at ${bestT.toStringAsFixed(2)} m of '
            '${members[bestK].length.toStringAsFixed(2)} m from B${r.index}');
      }
    }
    for (final e in carriers.entries) {
      print('carrier B${e.key}: ${e.value.join(" | ")}');
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
