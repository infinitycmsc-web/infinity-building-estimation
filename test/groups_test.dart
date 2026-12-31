import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('groups every two floors', () {
    final g = columnGroups(10);
    for (final x in g) {
      print('${x.label}: floors ${x.firstFloor}..${x.lastFloor}, above ${floorsAboveGroup(g, x, 10)}');
    }
    final split = columnGroups(10, splitFloors: {4});
    print('with floor 4 split out: ${split.map((e) => e.label).toList()}');
  });
}
