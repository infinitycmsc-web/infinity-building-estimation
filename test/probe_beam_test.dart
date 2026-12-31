import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('cantilever member', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    for (final r in rows.where((r) => r.caseName.contains('cantilever') || r.overhangStart > 0.3 || r.overhangEnd > 0.3)) {
      print('M${r.index} ${r.caseName} len=${r.length.toStringAsFixed(2)} '
          'sup=${r.supportTs.map((t) => t.toStringAsFixed(2)).toList()} '
          'overhangStart=${r.overhangStart.toStringAsFixed(2)} overhangEnd=${r.overhangEnd.toStringAsFixed(2)} '
          '(${r.member.x1.toStringAsFixed(2)},${r.member.y1.toStringAsFixed(2)})->(${r.member.x2.toStringAsFixed(2)},${r.member.y2.toStringAsFixed(2)})');
    }
  });
}
