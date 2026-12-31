import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('groups and the step-down', () {
    final g = columnGroups(10);
    print(g.map((e) => '${e.label} (${e.firstFloor}..${e.lastFloor})').toList());
    for (var i = 0; i < g.length; i++) {
      final s = steppedSection(0.30, 1.20, i);
      print('${g[i].label}: 30x120 -> ${(s.b * 100).round()}x${(s.h * 100).round()}');
    }
  });
}
