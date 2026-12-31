import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('the slab positive coefficient is the interior one, not a band midpoint', () {
    const wx = 10.25, a = 3.008;
    final before = wx * a * a / 8.0 * 0.8;
    final after = wx * a * a * kSlabPosCoeff;
    print('bay 3.008 m, wx 10.25: moment was ${before.toStringAsFixed(2)} with the 0.8, '
        'now ${after.toStringAsFixed(2)} with 1/16');
    print('change ${((after / before - 1) * 100).toStringAsFixed(1)} per cent');
    expect(kSlabPosCoeff, 1 / 16);
    expect(after, lessThan(before));
  });
}
