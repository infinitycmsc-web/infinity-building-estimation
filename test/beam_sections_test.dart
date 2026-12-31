import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('beam sections render', () async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    if (!f.existsSync()) {
      markTestSkipped('no fixture');
      return;
    }
    final rep = analyseDxf(f.readAsStringSync());
    final plan = analysePlan(rep, slabT: 0.20, use: 'residential', floors: 4, storeyHeight: 3.0);
    final types = beamSectionTypes(plan.beams, cover: 40, tieDia: 10, tieMax: 250);
    print('beams ${plan.beams.length} types ${types.length} dropped ${plan.longBeamsDropped} maxSpan ${plan.maxSpan.toStringAsFixed(2)}');
    for (final t in types.take(6)) {
      print('  ${t.b.round()}x${(t.h * 1000).round()} top ${t.top.label} (${t.asTop.toStringAsFixed(0)} req) '
          'bottom ${t.bottom.label} (${t.asBottom.toStringAsFixed(0)} req) T${t.stirrup.dia}@${t.stirrup.spacing.round()} '
          'qU=${t.stirrup.qU.toStringAsFixed(2)} beams=${t.beams.length}');
    }
    final pdf = await buildBeamSectionsPdf(plan.beams, projectName: 'structural (1).dxf',
        longDropped: plan.longBeamsDropped, maxSpan: plan.maxSpan);
    File('/tmp/beam-sections.pdf').writeAsBytesSync(pdf);
    print('PDF ${pdf.length} bytes');
  });
}
