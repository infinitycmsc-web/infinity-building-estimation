import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('panels after closing at columns', () async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final model = buildBeamMembers(rep);
    final ps = findSlabPanels(model.members, rep: rep);
    var tot = 0.0, rect = 0, colOnly = 0;
    for (final p in ps) {
      tot += p.area;
      final fill = p.area / (p.width * p.height);
      if (p.rectangular) rect++;
      if (p.columnSides > 0) colOnly++;
      // ignore: avoid_print
      print('P${p.index} sides ${p.sides} beamSides ${p.beamSides} columnSides ${p.columnSides} '
          'area ${p.area.toStringAsFixed(2)} bbox ${p.width.toStringAsFixed(2)}x${p.height.toStringAsFixed(2)} '
          'fill ${fill.toStringAsFixed(2)} rect ${p.rectangular}');
    }
    // ignore: avoid_print
    print('TOTAL regions ${ps.length} rectangles ${rect} withAColumnOnlySide ${colOnly} area ${tot.toStringAsFixed(2)} of ${(rep.spanX * rep.spanY).toStringAsFixed(2)}');
  });
}
