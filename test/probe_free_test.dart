import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the six free ends, measured with the corrected marks', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final members = buildBeamMembers(rep).members;
    String mark(int i) => 'B${i + 1}';
    double seg(double px, double py, double ax, double ay, double bx, double by) {
      final dx = bx - ax, dy = by - ay; final l2 = dx * dx + dy * dy;
      var t = l2 < 1e-12 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / l2;
      t = t.clamp(0.0, 1.0);
      return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
    }
    final targets = <List<num>>[[2, 1], [8, 0], [9, 0], [37, 1], [38, 0], [38, 1]];
    for (final t in targets) {
      final m = (t[0] as num).toInt() - 1; // 0-based member
      final end = (t[1] as num).toInt();
      final o = members[m];
      final x = end == 0 ? o.x1 : o.x2, y = end == 0 ? o.y1 : o.y2;
      print('=== ${mark(m)} ${end == 0 ? "start" : "end"} at ${x.toStringAsFixed(3)}, ${y.toStringAsFixed(3)}  len ${o.length.toStringAsFixed(3)} w ${o.width.toStringAsFixed(3)}');
      var bc = 1e9;
      for (final c in rep.columns) {
        final d = math.sqrt(math.pow(c.cx - x, 2) + math.pow(c.cy - y, 2));
        bc = math.min(bc, d);
      }
      print('    nearest column centre ${bc.toStringAsFixed(3)} m');
      final near = <String>[];
      for (var k = 0; k < members.length; k++) {
        if (k == m) continue;
        final p = members[k];
        final d = seg(x, y, p.x1, p.y1, p.x2, p.y2);
        if (d <= 1.5) {
          final face = d - p.width / 2;
          near.add('${mark(k)}(w ${p.width.toStringAsFixed(2)}) centreline ${d.toStringAsFixed(3)} face ${face.toStringAsFixed(3)}');
        }
      }
      print('    within 1.5 m: ${near.isEmpty ? "none" : near.join("; ")}');
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
