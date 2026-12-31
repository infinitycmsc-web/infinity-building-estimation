import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('panels from his slab layers', () async {
    final f = File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final set = panelsFromSlabLayers(rep);
    // ignore: avoid_print
    print('panels ${set.panels.length} dropped ${set.droppedDegenerate} notFour ${set.keptNotFourSided} area ${set.totalArea.toStringAsFixed(2)} voids ${set.voidArea.toStringAsFixed(2)}');
    var byLayer = <String, int>{};
    for (final p in set.panels) { byLayer[p.layer] = (byLayer[p.layer] ?? 0) + 1; }
    // ignore: avoid_print
    print('by layer $byLayer');
    for (final p in set.panels) {
      // ignore: avoid_print
      print('  P${p.index} ${p.layer} t=${p.thickness.toStringAsFixed(2)} ${p.width.toStringAsFixed(2)}x${p.height.toStringAsFixed(2)} '
          'area ${p.area.toStringAsFixed(2)} sides ${p.sides} rect ${p.rectangular} r ${p.ratio.toStringAsFixed(2)}');
    }
    // cross-check against the beam-derived regions
    final model = buildBeamMembers(rep);
    final regions = findSlabPanels(model.members, rep: rep);
    final ra = regions.fold<double>(0, (a, p) => a + p.area);
    // ignore: avoid_print
    print('CROSSCHECK beam regions ${regions.length} area ${ra.toStringAsFixed(2)} vs slab outlines ${set.panels.length} area ${set.totalArea.toStringAsFixed(2)} diff ${(set.totalArea - ra).toStringAsFixed(2)}');
  });
}
