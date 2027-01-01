import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';
import 'package:infinity_estimation/plan_inputs.dart';

/// Parse his file with the app's own reader and write the three files the chain
/// needs, so the tool side can check them without the app running.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('dump parse', () async {
    final f = File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf');
    if (!f.existsSync()) { markTestSkipped('no fixture'); return; }
    final out = Directory('/tmp/parse_new');
    if (!out.existsSync()) out.createSync(recursive: true);
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    File('/tmp/parse_new/plan_geometry.json').writeAsStringSync(planGeometryJson(rep));
    File('/tmp/parse_new/continuity_list.json').writeAsStringSync(continuityListJson(rep));
    File('/tmp/parse_new/loads_design.json').writeAsStringSync(loadsDesignJson(rep));
    print('dumped to /tmp/parse_new');
  });
}
