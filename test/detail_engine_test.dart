import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('detailing engine', () async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    if (!f.existsSync()) { markTestSkipped('no fixture'); return; }
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final kase = {for (final c in kBeamCases) c.id: c};
    var done = 0;
    for (final r in rows.where((r) => r.settled)) {
      final c = r.caseName.startsWith('continuous') ? kase['beam.continuous']!
          : r.caseName == 'simple_cantilever' ? kase['beam.simple_cantilever']!
          : kase['beam.simple']!;
      final d = detailMember(r, c);
      done++;
      if (done <= 8) {
        print('M${d.memberIndex} ${d.caseName} spans ${d.spans.map((v) => v.toStringAsFixed(2)).join("+")} '
            'rules ${d.ruleValues.map((k, v) => MapEntry(k, v.round()))}');
        for (final b in d.bars) {
          print('   ${b.mark} ${b.count}T${b.dia} ${b.fromM.toStringAsFixed(2)}..${b.toM.toStringAsFixed(2)} '
              '(${b.lengthM.toStringAsFixed(2)} m) ${b.role} - ${b.note}');
        }
      }
    }
    print('detailed $done members');
  });
}
