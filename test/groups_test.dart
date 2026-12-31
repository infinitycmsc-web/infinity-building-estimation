import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('groups and the step-down', () {
    for (final top in [10, 9]) {
      final g = columnGroups(top);
      print('top floor $top: ${g.map((e) => '${e.label} [${e.floors}] above ${floorsAboveGroup(e, top)}').toList()}');
    }
    final g = columnGroups(10);
    for (var i = 0; i < g.length; i++) {
      final s = steppedSection(0.30, 1.20, i);
      print('${g[i].label}: 30x120 -> ${(s.b * 100).round()}x${(s.h * 100).round()}${s.atFloor ? "  at the floor, cannot step further" : ""}');
    }
  });
}
