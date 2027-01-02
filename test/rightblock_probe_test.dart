import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('probe right block', () async {
    final f = File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf');
    if (!f.existsSync()) { markTestSkipped('no fixture'); return; }
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    print('COLUMNS ${rep.columns.length}  BLOCKS ${rep.blocks}');
    print('COLUMNS RIGHT OF 40 ${rep.columns.where((c) => c.cx > 40).length}');
    print('SLABS ${rep.slabs.length}  right ${rep.slabs.where((s) => s.pts.any((p) => p[0] > 40)).length}');
    print('WALLS ${rep.walls.length}  right ${rep.walls.where((w) => w.x1 > 40).length}');
    print('BEAMS ${rep.beams.length}  right ${rep.beams.where((b) => b.x1 > 40).length}');

  });
}
