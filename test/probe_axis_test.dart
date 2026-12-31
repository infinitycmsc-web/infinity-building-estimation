import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('axes and levels in his file', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final ents = dxfEntities(text);
    final texts = ents.where((e) => e.type == 'TEXT' || e.type == 'MTEXT').toList();
    print('texts ${texts.length}');
    for (final t in texts) {
      print('  layer ${t.layer} at ${t.xs.first.toStringAsFixed(2)},${t.ys.first.toStringAsFixed(2)} "${t.text}"');
    }
    final rep = analyseDxf(text);
    print('xAxes ${rep.xAxes}');
    print('yAxes ${rep.yAxes}');
    print('x bubbles ${rep.xAxisBubbles.map((b) => "${b.txt}@${b.x.toStringAsFixed(2)},${b.y.toStringAsFixed(2)}r${b.r.toStringAsFixed(2)}").toList()}');
    print('y bubbles ${rep.yAxisBubbles.map((b) => "${b.txt}@${b.x.toStringAsFixed(2)},${b.y.toStringAsFixed(2)}r${b.r.toStringAsFixed(2)}").toList()}');
    final circles = ents.where((e) => e.type == 'CIRCLE').length;
    print('circles $circles');
    for (final e in ents.where((e) => e.type == 'CIRCLE')) {
      print('  circle layer ${e.layer} at ${e.xs.first.toStringAsFixed(2)},${e.ys.first.toStringAsFixed(2)} r ${e.text}');
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
