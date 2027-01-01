import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('what B17 needs to carry 744.8 mm2', () {
    const asReq = 744.76;
    for (final w in [120.0, 150.0, 200.0, 250.0, 300.0, 350.0]) {
      final one = barChoiceInWidth(asReq, w / 1000);
      final two = barArrangement(asReq, w / 1000);
      print('width ${w.toInt()} mm: one layer -> $one ; with layers -> $two');
    }
    print('bars in one layer at 120 mm: T12 ${barsInOneLayer(0.120, 12)}, T16 ${barsInOneLayer(0.120, 16)}, T18 ${barsInOneLayer(0.120, 18)}');
  });
}
