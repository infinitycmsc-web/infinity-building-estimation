import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the members marked B30 and B35, and the six free ends, in the sheet marks', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final members = buildBeamMembers(rep).members;
    // the sheet's mark for a row is B${index+1}; rows are 1-based, so mark N is the row with index N-1
    String markOfIndex(int idx) => 'B${idx + 1}';
    for (final mark in [30, 35, 40, 51]) {
      final r = rows.firstWhere((q) => q.index == mark - 1);
      final m = r.member;
      print('${markOfIndex(mark - 1)}: ${m.x1.toStringAsFixed(3)},${m.y1.toStringAsFixed(3)} -> ${m.x2.toStringAsFixed(3)},${m.y2.toStringAsFixed(3)} len ${m.length.toStringAsFixed(3)} w ${m.width.toStringAsFixed(3)} case ${r.caseName}');
    }
    double seg(double px, double py, double ax, double ay, double bx, double by) {
      final dx = bx - ax, dy = by - ay; final l2 = dx * dx + dy * dy;
      var t = l2 < 1e-12 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / l2;
      t = t.clamp(0.0, 1.0);
      return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
    }
    final b30 = rows.firstWhere((q) => q.index == 29).member;
    final b35 = rows.firstWhere((q) => q.index == 34).member;
    final d = seg((b30.x1 + b30.x2) / 2, (b30.y1 + b30.y2) / 2, b35.x1, b35.y1, b35.x2, b35.y2);
    print('B30 centre to the B35 line: ${d.toStringAsFixed(3)} m');
    print('B30 ends: ${b30.x1.toStringAsFixed(2)},${b30.y1.toStringAsFixed(2)} and ${b30.x2.toStringAsFixed(2)},${b30.y2.toStringAsFixed(2)}');
    print('B35 ends: ${b35.x1.toStringAsFixed(2)},${b35.y1.toStringAsFixed(2)} and ${b35.x2.toStringAsFixed(2)},${b35.y2.toStringAsFixed(2)}');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
