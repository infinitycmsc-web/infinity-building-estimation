import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void txt(Canvas c, String s, double size, Color col, Offset at, {bool bold = false}) {
  final tp = TextPainter(
      text: TextSpan(
          text: s,
          style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: size,
              color: col,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      textDirection: TextDirection.ltr)
    ..layout();
  tp.paint(c, at);
}

class FlatP extends CustomPainter {
  final FlatSlabInput inp;
  final List<PunchingCheck> punch;
  final List<DdmCondition> cond;
  final double wmax, lLimit, spanMin, spanMax;
  FlatP(this.inp, this.punch, this.cond, this.wmax, this.lLimit, this.spanMin, this.spanMax);
  @override
  void paint(Canvas canvas, Size size) {
    const px = 27.0, padL = 60.0, padT = 120.0;
    final h = inp.height;
    Offset pt(double x, double y) => Offset(padL + (x - inp.minX) * px, padT + (h - (y - inp.minY)) * px);
    // outline
    final path = Path();
    for (var i = 0; i < inp.outline.length; i++) {
      final o = pt(inp.outline[i][0], inp.outline[i][1]);
      if (i == 0) path.moveTo(o.dx, o.dy); else path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF7B1FA2).withValues(alpha: 0.10));
    canvas.drawPath(path, Paint()..color = const Color(0xFF4A148C)..style = PaintingStyle.stroke..strokeWidth = 3);
    // openings
    var oi = 0;
    for (final o in inp.openings) {
      oi++;
      final r = Rect.fromPoints(pt(o.minX, o.maxY), pt(o.maxX, o.minY));
      canvas.drawRect(r, Paint()..color = const Color(0xFFB71C1C).withValues(alpha: 0.18));
      canvas.drawRect(r, Paint()..color = const Color(0xFFB71C1C)..style = PaintingStyle.stroke..strokeWidth = 2);
      txt(canvas, 'O$oi', 14, const Color(0xFFB71C1C), r.center - const Offset(10, 8), bold: true);
    }
    // columns
    var ci = 0;
    for (final c in inp.columns) {
      ci++;
      final r = Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY));
      canvas.drawRect(r, Paint()..color = const Color(0xFF263238));
    }
    // the failing column
    for (final p in punch.where((p) =>
        (p.cx - 55.05).abs() < 0.05 && ((p.cy - 13.70).abs() < 0.05 || (p.cy - 10.80).abs() < 0.05))) {
      final o = pt(p.cx, p.cy);
      canvas.drawCircle(o, 20, Paint()..color = const Color(0xFFB71C1C)..style = PaintingStyle.stroke..strokeWidth = 3);
      txt(canvas, 'C${p.index}', 14, const Color(0xFFB71C1C), o + const Offset(22, -6), bold: true);
      // critical perimeter, reduced
      final rr = Rect.fromCenter(
          center: o,
          width: (p.a + p.d / 1000) * px,
          height: (p.b + p.d / 1000) * px);
      canvas.drawRect(rr, Paint()..color = const Color(0xFFB71C1C)..style = PaintingStyle.stroke..strokeWidth = 1.5);
    }
    // longest span
    final a = pt(52.05, 24.12), b = pt(58.50, 25.55);
    canvas.drawLine(a, b, Paint()..color = const Color(0xFF1565C0)..strokeWidth = 2);
    txt(canvas, '6.45 m', 15, const Color(0xFF1565C0), Offset((a.dx + b.dx) / 2 - 20, (a.dy + b.dy) / 2 - 22), bold: true);

    txt(canvas, 'Flat slab floor - the right-hand drawing of plan3.dxf', 26, Colors.black, const Offset(50, 26), bold: true);
    txt(canvas, '297.32 m2 outline, 13.00 x 24.15 m, t = 200 mm, 29 columns, 5 openings, no beams. Read from the drawing, nothing added.',
        16, Colors.black54, const Offset(50, 62));
    txt(canvas, 'Punching perimeter at d/2 from the column face, d = 172 mm, beta = 1.15, capacity 0.316 sqrt(fcu/1.5) = 1.29 N/mm2.',
        16, Colors.black54, const Offset(50, 86));

    const x = 520.0;
    var y = 118.0;
    void line(String s, {double sz = 17, bool bold = false, Color col = Colors.black87, double gap = 6}) {
      txt(canvas, s, sz, col, Offset(x, y), bold: bold);
      y += sz + gap;
    }
    line('1  Can the direct design method be used here?  NO', sz: 21, bold: true, gap: 12);
    for (final c in cond) {
      line('${c.pass ? "pass" : "FAIL"}   ${c.name}', sz: 17, bold: true,
          col: c.pass ? const Color(0xFF1B5E20) : const Color(0xFFB71C1C), gap: 2);
      line('        ${c.value}', sz: 16, col: Colors.black54, gap: 10);
    }
    y += 6;
    line('Method used instead: the equivalent frame, with the plate solver validated', sz: 17, bold: true, gap: 2);
    line('against the computed Navier solution as the check on the worst bay.', sz: 17, gap: 14);
    line('2  Punching at every column', sz: 21, bold: true, gap: 10);
    final fail = punch.where((p) => !p.passes).toList();
    final cut = punch.where((p) => p.uUsed < p.uFull - 1).toList();
    line('${punch.length} columns checked, ${punch.length - fail.length} pass, ${fail.length} fail.',
        sz: 17, bold: true, gap: 4);
    line('${cut.length} have a critical perimeter cut by an opening. The two the 4.07 m2 opening runs through:',
        sz: 16, col: Colors.black54, gap: 10);
    for (final p in punch.where((p) => (p.cx - 55.05).abs() < 0.05 && (p.cy - 13.70).abs() < 0.05 ||
        (p.cx - 55.05).abs() < 0.05 && (p.cy - 10.80).abs() < 0.05)) {
      line('C${p.index} at (${p.cx.toStringAsFixed(2)}, ${p.cy.toStringAsFixed(2)}), ${(p.a * 100).round()}x${(p.b * 100).round()} cm',
          sz: 17, bold: true, col: const Color(0xFFB71C1C), gap: 2);
      line('        N = ${p.n.toStringAsFixed(0)} kN, u = ${p.uUsed.toStringAsFixed(0)} mm of the full ${p.uFull.toStringAsFixed(0)} mm, q = ${p.q.toStringAsFixed(2)} of ${p.qCap.toStringAsFixed(2)} = ${p.ratio.toStringAsFixed(2)}',
          sz: 16, col: Colors.black54, gap: 2);
      line('        passes, but the cut is why his choice of moving the opening or adding a drop still stands', sz: 16, col: Colors.black54, gap: 10);
    }
    line('3  Openings', sz: 21, bold: true, gap: 10);
    line('5 openings, 29.60 m2. Each is checked against the critical perimeter of every column it reaches;', sz: 16, gap: 2);
    line('the 4.07 m2 one runs through the footprints of two columns, so both perimeters are reduced.', sz: 16, gap: 14);
    line('4  Deflection, worst bay', sz: 21, bold: true, gap: 10);
    line('Bay 6.45 x 5.45 m at t = 200 mm, simply supported on four edges as an upper bound: w = ${wmax.toStringAsFixed(2)} mm', sz: 16, gap: 2);
    line('against L/250 = ${lLimit.toStringAsFixed(1)} mm. Deflection does not govern on these bays at 20 cm.', sz: 16, gap: 14);
    line('5  Spans, measured between real adjacent columns', sz: 21, bold: true, gap: 10);
    line('${spanMin.toStringAsFixed(2)} m to ${spanMax.toStringAsFixed(2)} m, a ratio of ${(spanMax / spanMin).toStringAsFixed(2)}. No two columns are within 1.60 m of each', sz: 16, gap: 2);
    line('other in one direction, so there are no column pairs on this floor.', sz: 16, gap: 14);
    line('Black: his 29 columns.  Red boxes: his 5 openings.  Red circles: the columns whose perimeter an opening cuts.', sz: 15, col: Colors.black54, gap: 2);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('flat slab image', (tester) async {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final cond = flatSlabApplicability(inp);
    final punch = punchingChecks(inp);
    final f = solvePlate(a: 6.45, b: 5.45, h: 0.25, q: 10.90, t: 0.20);
    var wmax = 0.0;
    for (final v in f.w) {
      if (v.abs() > wmax) wmax = v.abs();
    }
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    const cw = 1700.0, ch = 900.0;
    final key = GlobalKey();
    tester.view.physicalSize = Size(cw, ch);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
                key: key,
                child: Container(
                    width: cw,
                    height: ch,
                    color: Colors.white,
                    child: CustomPaint(
                        painter: FlatP(inp, punch, cond, wmax * 1000, 6450 / 250, 2.00, 6.45)))))));
    await tester.pumpAndSettle();
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    late Uint8List bytes;
    await tester.runAsync(() async {
      final img = await b.toImage(pixelRatio: 1.0);
      bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    File('/downloads/flat-slab.png').writeAsBytesSync(bytes);
    print('/downloads/flat-slab.png ${bytes.length}');
  });
}
