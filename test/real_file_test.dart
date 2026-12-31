import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const files = [
    '/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf',
    '/workspace/fixtures/plan3-33487b67-d51fa36d.dxf',
  ];
  for (final f in files) {
    test('reader on ${f.split('/').last}', () async {
      if (!File(f).existsSync()) {
        markTestSkipped('file not present');
        return;
      }
      final rep = analyseDxf(File(f).readAsStringSync());
      final walls = rep.shearWalls
          .map((w) => '${(w.maxX - w.minX).toStringAsFixed(2)}x${(w.maxY - w.minY).toStringAsFixed(2)}@${w.layer}')
          .join(' ');
      final st = rep.stairs
          .map((s) => '${s.treads}t ${s.width.toStringAsFixed(2)}x${s.length.toStringAsFixed(2)} ${s.source}')
          .join(' ');
      final plan = analysePlan(rep);
      final out = buildSheetsFromPlan(rep, plan);
      final pdf = await buildSheetsPdf(out);
      File('/tmp/sheets-${f.split('/').last.replaceAll(' ', '_')}.pdf').writeAsBytesSync(pdf);
      File('/tmp/sheets-${f.split('/').last.replaceAll(' ', '_')}.dxf').writeAsStringSync(out.finish());
      // ignore: avoid_print
      print('PDF ${out.sheets} sheets, ${pdf.length} bytes');
      // ignore: avoid_print
      print('BUBBLES x=${rep.xAxisBubbles.map((t) => '${t.txt}@${t.x.toStringAsFixed(1)}').join(',')} | y=${rep.yAxisBubbles.map((t) => '${t.txt}@${t.y.toStringAsFixed(1)}').join(',')}');
      // ignore: avoid_print
      print('RESULT ${f.split('/').last} | columns=${rep.columns.length} raw=${rep.columnsRaw} dup=${rep.duplicatesDropped} blocks=${rep.blocks} | walls=${rep.shearWalls.length} [$walls] | beams=${rep.beams.length} ${rep.beamLength.toStringAsFixed(1)}m | slabs=${rep.slabs.length} ${rep.slabArea.toStringAsFixed(1)}m2 | voids=${rep.voidsCount} ${rep.voidsArea.toStringAsFixed(1)}m2 | axes=${rep.xAxes.length}x${rep.yAxes.length} span=${rep.spanX.toStringAsFixed(2)}x${rep.spanY.toStringAsFixed(2)} | stairs=${rep.stairs.length} [$st] | units=${rep.unitsScale} inferred=${rep.unitsInferred} unread=${rep.unread} | bays=${plan.bays.length} bayArea=${plan.bayArea.toStringAsFixed(1)}');
    });
  }
}
