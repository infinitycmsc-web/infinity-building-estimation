import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('sides of every real panel, beam width as an argument', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final all = panelsFromSlabLayers(rep).panels;
    final voids = rep.voids.where((v) => v.pts.length >= 3).map((v) => v.pts).toList();
    final out = <Map<String, dynamic>>[];
    for (final p in all.where((p) => p.area >= 5 && p.index != 23)) {
      final r = readPanelSides(p, all, voids, beamWidth: 0.25);
      out.add({'index': p.index, 'cls': r.classification, 'meaning': r.meaning,
        'sides': r.sides.map((s) => s.text).toList(),
        'continuous': r.continuousSides});
      print('P${p.index} ${r.classification}: ${r.sides.map((s) => s.text).join(' | ')}');
    }
    File('/workspace/repo/docs/panel_sides.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    final p16 = readPanelSides(all.firstWhere((q) => q.index == 16), all, voids, beamWidth: 0.25);
    expect(p16.classification, 'interior');
    expect(p16.sides.length, 4);
    for (final s in p16.sides) { expect(s.panel, closeTo(1.0, 0.001)); }
  });
}
