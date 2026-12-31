import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('column sections render', () async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    if (!f.existsSync()) {
      markTestSkipped('no fixture');
      return;
    }
    final rep = analyseDxf(f.readAsStringSync());
    final plan = analysePlan(rep, slabT: 0.20, use: 'residential', floors: 4, storeyHeight: 3.0);
    final cols = designColumns(rep, plan);
    print('columns ${cols.length} failing ${cols.where((c) => !c.ok).length}');
    for (final c in cols.take(5)) {
      print('  C${c.index} ${c.b.round()}x${c.t.round()} N=${c.axialKN.toStringAsFixed(0)} M=${c.momentKNm.toStringAsFixed(1)} '
          'bars ${c.bars?.label} ${c.pct.toStringAsFixed(2)}% ${c.note}');
    }
    final pdf = await buildColumnSectionsPdf(cols, projectName: 'structural (1).dxf');
    File('/tmp/column-sections.pdf').writeAsBytesSync(pdf);
    print('PDF ${pdf.length}');
  });
}
