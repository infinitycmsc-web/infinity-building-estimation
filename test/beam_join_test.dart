import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('beam designs become schedule specs with their own shear spacing', () {
    const design = SlabDesign(inadequate: false, as: 603, asCalc: 500, asMin: 288, k: 0.05,
        z: 400, d: 540, governedBy: 'moment');
    final beams = [
      const BeamDesign(0, 6.0, 0.60, 80, 60, 40, 2.5, 'interior', 'deflection', design, design, false),
      const BeamDesign(1, 4.5, 0.60, 70, 50, 260, 2.0, 'end_span', 'deflection', design, design, false),
    ];
    final specs = beamBbsSpecsFrom(beams);
    for (final s in specs) {
      print('${s.mark}: ${s.bottomCount}T${s.bottomDia} bottom, ${s.topCount}T${s.topDia} top, '
          'stirrups at ${(s.stirrupSpacing * 1000).round()} mm over ${s.lengthM} m');
    }
    expect(specs.length, 2);
    expect(specs[0].stirrupSpacing, greaterThan(specs[1].stirrupSpacing));
    expect(specs[0].bottomCount, 3); // 603 mm2 / 201 mm2 per T16 = 3.0
  });
}
