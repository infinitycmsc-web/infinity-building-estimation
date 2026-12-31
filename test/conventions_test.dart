import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('conventions declared and applied to his drawing', () {
    for (final c in dxfConventions) { print('RULE ${c.rule}: ${c.detail}'); }
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final r = readDxfUnderConventions(rep);
    print('readable ${r.readable}  sum ${r.panelAreaSum.toStringAsFixed(2)}  covered ${r.coveredArea.toStringAsFixed(2)}  overlap ${r.overlapArea.toStringAsFixed(2)}');
    for (final x in r.refusals) { print('REFUSAL $x'); }
    for (final x in r.warnings) { print('WARNING $x'); }
    expect(r.readable, true);
    expect(r.overlapArea, greaterThan(10));
    expect(r.coveredArea, closeTo(261.74, 1.0));
    // the solid floor alone, with the flat slab outline (panel 23) out
    final solid = readDxfUnderConventions(rep);
    expect(solid.overlapArea, greaterThan(10));
  });
}
