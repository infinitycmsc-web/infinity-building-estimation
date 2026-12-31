import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('plan3', () async {
    final f = File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final byLayer = <String, int>{};
    for (final b in rep.beams) { byLayer[b.layer] = (byLayer[b.layer] ?? 0) + 1; }
    // ignore: avoid_print
    print('BEAMS ${rep.beams.length} byLayer $byLayer columns ${rep.columns.length} slabs ${rep.slabs.length} span ${rep.spanX.toStringAsFixed(2)}x${rep.spanY.toStringAsFixed(2)}');
    final model = buildBeamMembers(rep);
    final panels = findSlabPanels(model.members, rep: rep);
    // ignore: avoid_print
    print('members ${model.members.length} strays ${model.strayLines.length} dirs ${model.directions}');
    // ignore: avoid_print
    print('regions ${panels.length} four-sided ${panels.where((p) => p.rectangular).length} area ${panels.fold<double>(0, (a, p) => a + p.area).toStringAsFixed(2)}');
  });
}
