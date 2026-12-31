import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('beam shear: light, heavy, and the spacing rule', () {
    final light = designBeamShear(vu: 40, b: 250, d: 460);
    print('V 40 kN: v ${light.v.toStringAsFixed(3)}  vc ${light.vc.toStringAsFixed(3)}  '
        'spacing ${light.spacing} mm  (${light.note})');
    final heavy = designBeamShear(vu: 150, b: 250, d: 460);
    print('V 150 kN: v ${heavy.v.toStringAsFixed(3)}  vc ${heavy.vc.toStringAsFixed(3)}  '
        'As/s ${heavy.asPerS.toStringAsFixed(3)}  spacing ${heavy.spacing} mm');
    final veryHeavy = designBeamShear(vu: 260, b: 250, d: 460);
    print('V 260 kN: v ${veryHeavy.v.toStringAsFixed(3)}  As/s ${veryHeavy.asPerS.toStringAsFixed(3)}  '
        'spacing ${veryHeavy.spacing} mm');
    expect(light.spacing, 300);
    expect(heavy.spacing, lessThanOrEqualTo(light.spacing)); // 300 still provides enough here
    expect(veryHeavy.spacing, lessThanOrEqualTo(heavy.spacing));
    expect(heavy.spacing % 25, 0);
    // by hand: v = 150000/(250*460) = 1.304; vc = 0.16*5 = 0.80;
    // As/s = 250*(1.304-0.80)/(0.87*350) = 0.414 mm2/mm
    expect(heavy.v, closeTo(1.304, 0.002));
    expect(heavy.asPerS, closeTo(0.414, 0.005));
  });
}
