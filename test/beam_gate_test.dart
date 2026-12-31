import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('does the slab reach the beams', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxf(text);
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    final beams = designBeamsFromCases(rep, rows, chains: chains);
    var total = 0.0;
    for (final b in beams) {
      total += b.wLine * b.span;
    }
    final set = panelsFromSlabLayers(rep);
    final panelArea = set.panels.where((p) => p.analysable).fold<double>(0, (a, p) => a + p.area);
    print('sum of w x span over the 40 designed beams: ${total.toStringAsFixed(0)} kN');
    print('slab load over the analysed panels: 10.90 x ${panelArea.toStringAsFixed(2)} = ${(10.90 * panelArea).toStringAsFixed(0)} kN');
    print('ratio ${(total / (10.90 * panelArea)).toStringAsFixed(3)}');
    print('beams not designed: ${rows.where((r) => !r.settled).length}');
    final widths = beams.map((b) => b.width).toSet();
    print('beam widths used: $widths');
  });
}
