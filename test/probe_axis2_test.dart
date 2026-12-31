import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the file that has bubbles', () {
    final text = latin1.decode(File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf').readAsBytesSync());
    final rep = analyseDxf(text);
    print('columns ${rep.columns.length} beams ${rep.beams.length} slabs ${rep.slabs.length}');
    var minx = 1e9, maxx = -1e9, miny = 1e9, maxy = -1e9;
    for (final c in rep.columns) { minx = math.min(minx, c.minX); maxx = math.max(maxx, c.maxX); miny = math.min(miny, c.minY); maxy = math.max(maxy, c.maxY); }
    print('col bbox ${minx.toStringAsFixed(2)} ${miny.toStringAsFixed(2)} ${maxx.toStringAsFixed(2)} ${maxy.toStringAsFixed(2)}');
    print('xAxes ${rep.xAxes.map((a) => a.toStringAsFixed(2)).toList()}');
    print('yAxes ${rep.yAxes.map((a) => a.toStringAsFixed(2)).toList()}');
    print('x bubbles ${rep.xAxisBubbles.map((b) => "${b.txt}@${b.x.toStringAsFixed(2)}").toList()}');
    print('y bubbles ${rep.yAxisBubbles.map((b) => "${b.txt}@${b.y.toStringAsFixed(2)}").toList()}');
    final ents = dxfEntities(text);
    print('texts ${ents.where((e) => e.type == 'TEXT').length}');
    for (final t in ents.where((e) => e.type == 'TEXT').take(40)) {
      print('  TEXT layer ${t.layer} at ${t.xs.first.toStringAsFixed(2)},${t.ys.first.toStringAsFixed(2)} "${t.text}"');
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
