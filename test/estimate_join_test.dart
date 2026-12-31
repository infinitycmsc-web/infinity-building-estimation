import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('the estimate uses the designs when it is given them', () {
    const design = SlabDesign(inadequate: false, as: 603, asCalc: 500, asMin: 288, k: 0.05,
        z: 400, d: 540, governedBy: 'moment');
    final beams = [
      const BeamDesign(0, 6.0, 0.60, 80, 60, 40, 2.5, 'interior', 'deflection', design, design, false),
      const BeamDesign(1, 4.5, 0.60, 70, 50, 260, 2.0, 'end_span', 'deflection', design, design, false),
    ];
    final m = AppModel()
      ..length = 13.0
      ..width = 24.0
      ..floors = 10
      ..solidSlab = true;
    final without = computeEstimate(m);
    final withDesigns = computeEstimate(m, beamDesigns: beams);
    print('steel kg without designs ${without.steelKg.toStringAsFixed(0)}, '
        'with designs ${withDesigns.steelKg.toStringAsFixed(0)}');
    expect(withDesigns.steelKg, isNotNull);
    // the two must differ, because one is a template and the other is designed
    expect((withDesigns.steelKg - without.steelKg).abs(), greaterThan(1));
  });
}
