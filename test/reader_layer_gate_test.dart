import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

/// A void polygon and a slab polygon are drawn with edges that are exactly
/// beam-proportioned, on the void and slab layers. Nothing on those layers may
/// become a beam or a column, however much it looks like one: C30, C31, B50 and
/// B51 on his plan all came from geometry that was column- or beam-shaped and
/// was never structure.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String rect(String layer, double x, double y, double w, double h, {int flag = 1}) => '''
0
LWPOLYLINE
8
$layer
90
4
70
$flag
10
$x
20
$y
10
${x + w}
20
$y
10
${x + w}
20
${y + h}
10
$x
20
${y + h}
''';

  String line(String layer, double x1, double y1, double x2, double y2) => '''
0
LINE
8
$layer
10
$x1
20
$y1
11
$x2
21
$y2
''';

  final dxf = '0\nSECTION\n2\nENTITIES\n'
      // a column on the column layer
      '${rect('0cols', 2.0, 2.0, 0.30, 0.60)}'
      // a void whose edges are 2.4 x 1.2 m, dead in the column and beam range
      '${rect('0voids', 6.0, 6.0, 2.40, 1.20)}'
      // a slab panel with a 1.0 x 1.2 m edge - exactly C30's shape
      '${rect('0s12', 10.0, 3.0, 1.00, 1.20)}'
      // one real beam on the beam layer
      '${line('0b12', 0.0, 0.0, 4.0, 0.0)}'
      '0\nENDSEC\n0\nEOF\n';

  test('void and slab layer geometry never becomes a beam or a column', () {
    final rep = analyseDxf(dxf);
    print('entities ${rep.entityCount} layers ${rep.layers} scale ${rep.unitsScale} inferred ${rep.unitsInferred}');
    print('columns ${rep.columns.length} slabs ${rep.slabs.length} voids ${rep.voids.length} beams ${rep.beams.length}');
    print('unread ${rep.unread}');
    expect(rep.voids.length, 1, reason: 'the void polygon is a void');
    expect(rep.slabs.length, 1, reason: 'the slab polygon is a slab');
    expect(rep.columns.length, 1,
        reason: 'only the 0cols rectangle is a column; the 1.0 x 1.2 slab polygon is not');
    expect(rep.beams.length, 1,
        reason: 'only the 0b12 line is a beam; no edge of the void or the slab is one');
    for (final b in rep.beams) {
      expect(b.layer.toLowerCase().contains('void'), isFalse);
      expect(b.layer.toLowerCase().contains('0s'), isFalse);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
