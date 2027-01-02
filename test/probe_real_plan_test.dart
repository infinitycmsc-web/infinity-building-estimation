// Probe: what the real reader makes of his own plan3.dxf, printed rather than
// assumed. Not a test of anything; it is a measurement.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('probe the real plan', () {
    const path = '/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf';
    final f = File(path);
    if (!f.existsSync()) {
      // ignore: avoid_print
      print('PROBE no fixture at $path');
      return;
    }
    final raw = f.readAsStringSync(encoding: const SystemEncoding());
    final rep = analyseDxf(raw);
    // ignore: avoid_print
    print('PROBE entities=${rep.entityCount} scale=${rep.unitsScale} inferred=${rep.unitsInferred}');
    // ignore: avoid_print
    print('PROBE layers=${rep.layers}');
    // ignore: avoid_print
    print('PROBE columns=${rep.columns.length} raw=${rep.columnsRaw} dropped=${rep.duplicatesDropped} blocks=${rep.blocks}');
    // ignore: avoid_print
    print('PROBE beams=${rep.beams.length} slabs=${rep.slabs.length} walls=${rep.walls.length} shearWalls=${rep.shearWalls.length} stairs=${rep.stairs.length}');
    // ignore: avoid_print
    print('PROBE voids=${rep.voidsCount} area=${rep.voidsArea} unread=${rep.unread}');
    for (final b in rep.beams.take(5)) {
      // ignore: avoid_print
      print('PROBE beam ${b.layer} ${b.x1},${b.y1} -> ${b.x2},${b.y2} len=${b.length}');
    }
  });
}
