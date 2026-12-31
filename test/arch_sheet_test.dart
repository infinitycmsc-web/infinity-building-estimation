import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('architectural shop sheet renders', (tester) async {
    final rep = analyseDxf(
        File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf')
            .readAsStringSync());
    final xs = [for (final x in rep.xAxes) x - rep.xAxes.first];
    final ys = [for (final y in rep.yAxes) y - rep.yAxes.first];
    final fp = buildFloorPlan(xs.last, ys.last, 3, 2,
        stationXs: xs,
        lineYs: ys,
        fileCols: [
          for (final c in rep.columns) PlanCol(c.cx - rep.xAxes.first, c.cy - rep.yAxes.first)
        ]);
    final bytes = await buildArchSheetPdf(rep, fp);
    await tester.runAsync(() => File('/tmp/arch_sheet.pdf').writeAsBytes(bytes));
    // ignore: avoid_print
    print('ARCH PDF ${bytes.length} bytes, rooms ${fp.rooms.length}, area ${fp.builtArea}');
  });
}
