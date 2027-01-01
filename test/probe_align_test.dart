import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('rows and members align', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final members = buildBeamMembers(rep).members;
    print('rows ${rows.length}, members ${members.length}');
    var mismatch = 0;
    for (final r in rows) {
      if (r.index < 0 || r.index >= members.length) { print('index out of range: ${r.index}'); continue; }
      final a = r.member, b = members[r.index];
      if ((a.x1 - b.x1).abs() > 1e-9 || (a.y1 - b.y1).abs() > 1e-9 || (a.x2 - b.x2).abs() > 1e-9 || (a.y2 - b.y2).abs() > 1e-9) {
        mismatch++;
        if (mismatch <= 5) print('mismatch B${r.index + 1}: row ${a.x1.toStringAsFixed(2)},${a.y1.toStringAsFixed(2)}->${a.x2.toStringAsFixed(2)},${a.y2.toStringAsFixed(2)} vs members[${r.index}] ${b.x1.toStringAsFixed(2)},${b.y1.toStringAsFixed(2)}->${b.x2.toStringAsFixed(2)},${b.y2.toStringAsFixed(2)}');
      }
    }
    print('mismatches $mismatch');
    print('indices: ${rows.take(6).map((r) => r.index).toList()} ... ${rows.skip(rows.length - 3).map((r) => r.index).toList()}');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
