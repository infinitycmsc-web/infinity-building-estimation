import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('what the reader reports against what the file holds', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    print('entityCount ${rep.entityCount}');
    print('layers ${jsonEncode(rep.layers)}');
    print('columns ${rep.columns.length} (raw ${rep.columnsRaw}, duplicates dropped ${rep.duplicatesDropped})');
    print('shearWalls ${rep.shearWalls.length}');
    print('beams ${rep.beams.length}');
    print('slabs ${rep.slabs.length}');
    print('voids ${rep.voids.length} area ${rep.voidsArea.toStringAsFixed(2)}');
    print('unread ${rep.unread}');
    final members = buildBeamMembers(rep).members;
    print('members ${members.length}');
    for (final m in members) {
      final lay = m.lines.isEmpty ? '' : rep.beams[m.lines.first - 1].layer;
      print('  ${m.x1.toStringAsFixed(3)},${m.y1.toStringAsFixed(3)} -> ${m.x2.toStringAsFixed(3)},${m.y2.toStringAsFixed(3)} len ${m.length.toStringAsFixed(3)} lines ${m.lines} layer $lay w ${m.width}');
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
