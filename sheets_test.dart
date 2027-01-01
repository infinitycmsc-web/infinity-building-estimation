// Runs the real DXF reader, the plan analysis and the seven-sheet export on the
// Flutter test VM, so the PDF path is executed on every build instead of first
// running on his phone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

String p(Object c, Object v) => '$c\n$v\n';

String fixtureDxf() {
  final b = StringBuffer();
  void pair(Object c, Object v) => b.write(p(c, v));

  pair(0, 'SECTION');
  pair(2, 'HEADER');
  pair(9, r'$INSUNITS');
  pair(70, 6);
  pair(0, 'ENDSEC');
  pair(0, 'SECTION');
  pair(2, 'ENTITIES');

  void line(String layer, double x1, double y1, double x2, double y2) {
    pair(0, 'LINE');
    pair(8, layer);
    pair(10, x1);
    pair(20, y1);
    pair(11, x2);
    pair(21, y2);
  }

  void rect(String layer, double x0, double y0, double x1, double y1,
      {bool closed = true}) {
    pair(0, 'LWPOLYLINE');
    pair(8, layer);
    pair(90, 4);
    pair(70, closed ? 1 : 0);
    for (final pt in [[x0, y0], [x1, y0], [x1, y1], [x0, y1]]) {
      pair(10, pt[0]);
      pair(20, pt[1]);
    }
  }

  void text(String layer, double x, double y, double h, String t) {
    pair(0, 'TEXT');
    pair(8, layer);
    pair(10, x);
    pair(20, y);
    pair(40, h);
    pair(1, t);
  }

  // 4 m bays: a 5 m gap would look like the duplicated-block split
  const xs = [0.0, 4.0, 8.0, 12.0, 16.0, 20.0];
  const ys = [0.0, 4.0, 8.0, 12.0, 16.0];

  // 30 columns on a 6 x 5 grid; one of them drawn on the slab layer 0S20
  for (final x in xs) {
    for (final y in ys) {
      final wrongLayer = (x == 8.0 && y == 8.0);
      rect(wrongLayer ? '0S20' : 'COLUMNS', x - 0.15, y - 0.30, x + 0.15, y + 0.30);
    }
  }

  // two shear walls 0.20 x 2.90
  rect('0wall', 0.0, 6.0, 0.20, 8.90);
  rect('0wall', 19.80, 6.0, 20.0, 8.90);

  // axes
  for (final x in xs) {
    line('AXIES', x, -1.0, x, 17.0);
  }
  for (final y in ys) {
    line('AXIES', -1.0, y, 21.0, y);
  }

  // beams on the grid
  for (final y in ys) {
    for (var i = 0; i < xs.length - 1; i++) {
      line('0b25', xs[i], y, xs[i + 1], y);
    }
  }
  for (final x in xs) {
    for (var i = 0; i < ys.length - 1; i++) {
      line('0b12', x, ys[i], x, ys[i + 1]);
    }
  }

  // slab panels on 0s12, an open 0s20 perimeter, and one void
  for (var i = 0; i < xs.length - 1; i++) {
    for (var j = 0; j < ys.length - 1; j++) {
      rect('0s12', xs[i], ys[j], xs[i + 1], ys[j + 1]);
    }
  }
  rect('0s20', 0.0, 0.0, 20.0, 16.0, closed: false);
  rect('0voids', 5.0, 4.0, 7.0, 6.0);

  // two stair flights of 8 treads each
  for (final ox in [9.0, 11.0]) {
    rect('STAIR', ox, 2.0, ox + 0.90, 4.80);
    for (var k = 1; k < 8; k++) {
      final y = 2.0 + k * 0.35;
      line('STAIR', ox, y, ox + 0.90, y);
    }
  }

  text('GENERAL', 1.0, 15.0, 0.20, 'FIXTURE - INFINITY SHEET TEST');

  pair(0, 'ENDSEC');
  pair(0, 'EOF');
  return b.toString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reads columns by geometry, shear walls and stairs', () {
    final rep = analyseDxf(fixtureDxf());
    expect(rep.columns.length, 30, reason: 'a column on 0S20 must still be a column');
    expect(rep.columns.where((c) => c.layer == '0S20').length, 1);
    expect(rep.shearWalls.length, 2);
    expect(rep.stairs.length, 2);
    expect(rep.stairs.every((f) => f.treads >= 5), isTrue);
    expect(rep.beams.isNotEmpty, isTrue);
    expect(rep.slabs.isNotEmpty, isTrue);
    expect(rep.xAxes.length, 6);
    expect(rep.yAxes.length, 5);
  });

  test('the seven sheets export as DXF and as PDF', () async {
    final rep = analyseDxf(fixtureDxf());
    final plan = analysePlan(rep);
    final out = buildSheetsFromPlan(rep, plan);

    expect(out.sheets, 7);
    final dxf = out.finish();
    expect(dxf.contains('LWPOLYLINE'), isTrue);
    expect(dxf.contains('النتائج مبدئية'), isTrue,
        reason: 'the Arabic line goes on every sheet');
    expect(out.arabic.length, 7);

    final pdf = await buildSheetsPdf(out);
    expect(pdf.length, greaterThan(20000), reason: 'a real vector PDF, not an empty one');
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');

    final dir = Directory.systemTemp.createTempSync('infinity-sheets');
    File('${dir.path}/sheets.pdf').writeAsBytesSync(pdf);
    File('${dir.path}/sheets.dxf').writeAsStringSync(dxf);
    // ignore: avoid_print
    print('SHEETS_OUT ${dir.path}');
  });
}
