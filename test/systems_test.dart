import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('systems are named, solid is the only one available', () {
    expect(kStructuralSystems.length, 6);
    expect(systemFor(StructuralSystem.solidSlab).available, true);
    for (final s in kStructuralSystems.where((e) => e.system != StructuralSystem.solidSlab)) {
      expect(s.available, false);
      expect(systemCanAnalyse(s.system), false);
    }
    // ignore: avoid_print
    print('systems: ${kStructuralSystems.map((e) => "${e.label}${e.available ? " (built)" : ""}").join(", ")}');
  });
}
