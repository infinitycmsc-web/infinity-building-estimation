import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the six unresolved support points, measured', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final members = buildBeamMembers(rep).members;
    final unresolved = [
      [3, 5.993], [9, 0.0], [10, 0.0], [38, 2.346], [39, 0.0], [39, 2.304],
    ];
    for (final u in unresolved) {
      final i = (u[0] as num).toInt();
      final t = (u[1] as num).toDouble();
      final m = rows.firstWhere((q) => q.index == i).member;
      final ux = (m.x2 - m.x1) / m.length, uy = (m.y2 - m.y1) / m.length;
      final x = m.x1 + ux * t, y = m.y1 + uy * t;
      print('=== B$i at station $t -> point ${x.toStringAsFixed(3)}, ${y.toStringAsFixed(3)}');
      print('    member runs ${m.x1.toStringAsFixed(3)},${m.y1.toStringAsFixed(3)} -> ${m.x2.toStringAsFixed(3)},${m.y2.toStringAsFixed(3)} len ${m.length.toStringAsFixed(3)} dir ${(math.atan2(uy, ux) * 180 / math.pi).toStringAsFixed(1)} deg');
      // nearest column
      var bestC = 1e9; String bestCn = '';
      for (final c in rep.columns) {
        final d = math.sqrt(math.pow(c.cx - x, 2) + math.pow(c.cy - y, 2));
        if (d < bestC) { bestC = d; bestCn = '${(c.maxX-c.minX).toStringAsFixed(2)}x${(c.maxY-c.minY).toStringAsFixed(2)}'; }
      }
      print('    nearest column centre ${bestC.toStringAsFixed(3)} m ($bestCn)');
      // every other member whose end is within 1.5 m
      for (var k = 0; k < members.length; k++) {
        if (k == i) continue;
        final o = members[k];
        for (final end in [0, 1]) {
          final ex = end == 0 ? o.x1 : o.x2, ey = end == 0 ? o.y1 : o.y2;
          final d = math.sqrt(math.pow(ex - x, 2) + math.pow(ey - y, 2));
          if (d > 1.5) continue;
          final vx = (o.x2 - o.x1) / o.length, vy = (o.y2 - o.y1) / o.length;
          final ang = math.atan2(vy, vx) * 180 / math.pi;
          final dot = (ux * vx + uy * vy).abs();
          final dev = math.acos(dot.clamp(0.0, 1.0)) * 180 / math.pi;
          print('    B${k + 1} end${end == 0 ? "A" : "B"} at ${ex.toStringAsFixed(3)},${ey.toStringAsFixed(3)} d=${d.toStringAsFixed(3)} dir=${ang.toStringAsFixed(1)} angleToSelf=${dev.toStringAsFixed(1)}');
        }
      }
      // is any other member passing within 0.30 m of the point (T junction)?
      for (var k = 0; k < members.length; k++) {
        if (k == i) continue;
        final o = members[k];
        final ax = o.x1, ay = o.y1, bx = o.x2, by = o.y2;
        final dx = bx - ax, dy = by - ay;
        final l2 = dx * dx + dy * dy;
        var s = ((x - ax) * dx + (y - ay) * dy) / l2;
        s = s.clamp(0.0, 1.0);
        final px = ax + s * dx, py = ay + s * dy;
        final d = math.sqrt(math.pow(x - px, 2) + math.pow(y - py, 2));
        if (d <= 0.30) print('    T: B${k + 1} passes ${d.toStringAsFixed(3)} m away at s=${s.toStringAsFixed(2)}');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
