import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('plan sheets render', () async {
    final f = File('/downloads/plan-slabs-e9820fc3.dxf');
    if (!f.existsSync()) {
      markTestSkipped('no file');
      return;
    }
    final ents = dxfEntities(latin1.decode(f.readAsBytesSync()));
    final bands = dxfPlanBands(ents);
    const names = ['GROUND FLOOR', 'FIRST FLOOR', 'SECOND FLOOR', 'ROOF'];
    for (var i = 0; i < bands.length; i++) {
      final plan = readArchPlan(ents, bands[i]);
      final pdf = await buildArchPlanSheetPdf(plan,
          planLabel: names[i],
          sheetNo: i + 1,
          sheetCount: bands.length,
          projectName: 'plan-slabs.dxf',
          fileDate: 'NOT IN FILE');
      File('/tmp/plan-${i + 1}.pdf').writeAsBytesSync(pdf);
      final total = plan.rooms.fold<double>(0, (a, r) => a + r.area);
      print('SHEET ${i + 1} ${names[i]} rooms=${plan.rooms.length} area=${total.toStringAsFixed(1)} bytes=${pdf.length}');
    }
  });
}
