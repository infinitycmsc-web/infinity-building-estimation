import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('beam and slab minimums are separate rules and both are stated', () {
    final beam = beamMinSteel.forSection(250, 460);
    final slab = slabMinSteel.forSection(1000, 114);
    print('beam 250x460: As,min ${beam.toStringAsFixed(0)} mm2  (${(beamMinSteel.ratio * 100).toStringAsFixed(2)} %)');
    print('slab 1000x114: As,min ${slab.toStringAsFixed(0)} mm2/m  (${(slabMinSteel.ratio * 100).toStringAsFixed(2)} %)');
    print('beam rule: ${beamMinSteel.rule}');
    print('beam source: ${beamMinSteel.source}');
    final gov = governingMinSteel(beamMinSteel, 250, 460, 900);
    print('governing with 900 mm2 from the moment: ${gov.toStringAsFixed(0)} mm2 (1.3 x 900 = ${(1.3 * 900).toStringAsFixed(0)})');
    expect(beamMinSteel.ratio, greaterThan(slabMinSteel.ratio));
    expect(governingMinSteel(beamMinSteel, 250, 460, 900), closeTo(1170, 1));
    expect(beamMinSteel.clauseVerified, false);
  });
}
