import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('beam layers and counts', () async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final byLayer = <String, int>{};
    for (final b in rep.beams) { byLayer[b.layer] = (byLayer[b.layer] ?? 0) + 1; }
    // ignore: avoid_print
    print('BEAM SEGMENTS ${rep.beams.length} by layer $byLayer');
    final model = buildBeamMembers(rep);
    final panels = findSlabPanels(model.members, rep: rep);
    final rect = panels.where((p) => p.rectangular).toList();
    var tot = 0.0; for (final p in panels) { tot += p.area; }
    // ignore: avoid_print
    print('members ${model.members.length} pairs ${model.pairs} singles ${model.singles} strays ${model.strayLines.length} dirs ${model.directions}');
    // ignore: avoid_print
    print('panels ${panels.length} four-sided ${rect.length} area ${tot.toStringAsFixed(2)}');
    for (final p in rect) {
      // ignore: avoid_print
      print('  FOUR ${p.width.toStringAsFixed(2)} x ${p.height.toStringAsFixed(2)} = ${p.area.toStringAsFixed(2)} m2');
    }
  });
}
