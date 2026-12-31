import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('column detail sheets render', () async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    if (!f.existsSync()) { markTestSkipped('no fixture'); return; }
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final plan = analysePlan(rep, slabT: 0.20, use: 'residential', floors: 4, storeyHeight: 3.0);
    final cols = designColumns(rep, plan);
    final pdf = await buildColumnDetailSheetsPdf(cols, projectName: 'structural (1).dxf');
    File('/tmp/column-details.pdf').writeAsBytesSync(pdf);
    print('PDF ${pdf.length} types ${cols.length}');
  });
}
