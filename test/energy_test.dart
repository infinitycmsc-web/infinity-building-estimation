import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('check 1: simply supported square against Navier', () {
    const a = 5.0, t = 0.20;
    const q = 10900.0; // Pa: 10.90 kN/m2
    final ref = navierSimplySupported(a: a, b: a, t: t, q: q, eMod: 25e9, nu: 0.2, x: a / 2, y: a / 2);
    for (final h in [0.50, 0.25]) {
      final nx = (a / h).round();
      final f = solveEnergyPlate(nx, nx, a / nx, q, t,
          isFixed: (i, j) => i == 0 || j == 0 || i == nx || j == nx);
      print('h ${h}: w max ${(f.wMax() * 1000).toStringAsFixed(3)} mm, '
          'iterations ${f.iterations}, residual ${f.residual.toStringAsExponential(1)}, '
          'load ${f.totalLoad.toStringAsFixed(0)} reaction ${f.totalReaction.toStringAsFixed(0)} '
          'ratio ${(f.totalReaction / f.totalLoad).toStringAsFixed(3)}');
    }
    print('reference at the centre: w ${(ref[0] * 1000).toStringAsFixed(3)} mm, Mx ${ref[1].toStringAsFixed(2)}');
  });
}
