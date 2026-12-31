import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('deflection of the worst bay', () {
    for (final bay in [[6.45, 5.45], [6.00, 5.45], [5.45, 5.53], [5.40, 3.40]]) {
      final f = solvePlate(a: bay[0], b: bay[1], h: 0.25, q: 10.90, t: 0.20);
      var wmax = 0.0;
      for (final v in f.w) {
        if (v.abs() > wmax) wmax = v.abs();
      }
      final long = bay[0] > bay[1] ? bay[0] : bay[1];
      print('bay ${bay[0]} x ${bay[1]} m, t 200: w max ${(wmax * 1000).toStringAsFixed(2)} mm, '
          'L/250 ${(long * 1000 / 250).toStringAsFixed(1)} mm, L/500 ${(long * 1000 / 500).toStringAsFixed(1)} mm, '
          'L/d ${(long * 1000 / 172).toStringAsFixed(1)}');
    }
  });
}
