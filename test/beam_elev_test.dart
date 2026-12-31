import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('beam elevations render', () async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    if (!f.existsSync()) {
      markTestSkipped('no fixture');
      return;
    }
    final rep = analyseDxf(f.readAsStringSync());
    final plan = analysePlan(rep, slabT: 0.20, use: 'residential', floors: 4, storeyHeight: 3.0);
    final cont = plan.beams.where((b) => b.continuous).length;
    print('beams ${plan.beams.length} continuous $cont');
    for (final b in plan.beams.take(4)) {
      print('  B${b.index} spans ${b.spans.map((v) => v.toStringAsFixed(2)).join("+")} '
          'longest ${b.span.toStringAsFixed(2)} h=${(b.h * 1000).round()} cont=${b.continuous}');
    }
    final pdf = await buildBeamElevationsPdf(plan.beams, projectName: 'structural (1).dxf');
    File('/tmp/beam-elevations.pdf').writeAsBytesSync(pdf);
    print('PDF ${pdf.length}');
  });
}
