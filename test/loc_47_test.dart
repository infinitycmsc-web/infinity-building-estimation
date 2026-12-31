import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void txt(Canvas c, String s, double size, Color col, Offset at, {bool bold = false}) {
  final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: col,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal)), textDirection: TextDirection.ltr)..layout();
  tp.paint(c, at);
}

const poly = [[60.8973, 26.8557], [60.8973, 26.5557], [61.8966, 26.4035], [61.9952, 26.3866], [61.9973, 26.6883]];

class LocP extends CustomPainter {
  final DxfReport rep;
  final FlatSlabInput inp;
  LocP(this.rep, this.inp);
  @override
  void paint(Canvas canvas, Size size) {
    const x0 = 53.4, x1 = 63.2, y0 = 24.6, y1 = 29.4;
    const px = 96.0, padL = 60.0, padT = 190.0;
    Offset pt(double x, double y) => Offset(padL + (x - x0) * px, padT + (y1 - y) * px);
    // his outline
    final path = Path();
    for (var i = 0; i < inp.outline.length; i++) {
      final o = pt(inp.outline[i][0], inp.outline[i][1]);
      if (i == 0) path.moveTo(o.dx, o.dy); else path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF4A148C)..style = PaintingStyle.stroke..strokeWidth = 2);
    // his beams
    for (final b in rep.beams) {
      canvas.drawLine(pt(b.x1, b.y1), pt(b.x2, b.y2), Paint()..color = const Color(0xFF9E9E9E)..strokeWidth = 1.4);
    }
    // his columns
    for (final c in rep.columns) {
      final r = Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY));
      canvas.drawRect(r, Paint()..color = const Color(0xFF263238));
    }
    // the two true polygons on top of his lines
    for (final e in [
      [0.0, 0.0, 'C17', 61.45, 26.62],
      [-5.60, 0.93, 'C18', 55.35, 27.55]
    ]) {
      final p = Path();
      for (var i = 0; i < poly.length; i++) {
        final o = pt(poly[i][0] + (e[0] as double), poly[i][1] + (e[1] as double));
        if (i == 0) p.moveTo(o.dx, o.dy); else p.lineTo(o.dx, o.dy);
      }
      p.close();
      canvas.drawPath(p, Paint()..color = const Color(0xFFB71C1C).withValues(alpha: 0.35));
      canvas.drawPath(p, Paint()..color = const Color(0xFFB71C1C)..style = PaintingStyle.stroke..strokeWidth = 3);
      final o = pt(e[3] as double, e[4] as double);
      canvas.drawCircle(o, 52, Paint()..color = const Color(0xFFB71C1C)..style = PaintingStyle.stroke..strokeWidth = 2);
      txt(canvas, e[2] as String, 22, const Color(0xFFB71C1C), o + const Offset(-16, -86), bold: true);
      txt(canvas, '(${(e[3] as double).toStringAsFixed(2)}, ${(e[4] as double).toStringAsFixed(2)})', 17,
          const Color(0xFFB71C1C), o + const Offset(-74, 58));
    }
    // inset of the whole floor with the zoom window
    const ipx = 15.0, ipadL = 1040.0, ipadT = 190.0;
    Offset ipt(double x, double y) => Offset(ipadL + (x - inp.minX) * ipx, ipadT + (inp.height - (y - inp.minY)) * ipx);
    final ip = Path();
    for (var i = 0; i < inp.outline.length; i++) {
      final o = ipt(inp.outline[i][0], inp.outline[i][1]);
      if (i == 0) ip.moveTo(o.dx, o.dy); else ip.lineTo(o.dx, o.dy);
    }
    ip.close();
    canvas.drawPath(ip, Paint()..color = const Color(0xFF4A148C)..style = PaintingStyle.stroke..strokeWidth = 1.6);
    for (final c in rep.columns) {
      canvas.drawRect(Rect.fromPoints(ipt(c.minX, c.maxY), ipt(c.maxX, c.minY)), Paint()..color = const Color(0xFF263238));
    }
    canvas.drawRect(Rect.fromPoints(ipt(x0, y1), ipt(x1, y0)),
        Paint()..color = const Color(0xFFB71C1C)..style = PaintingStyle.stroke..strokeWidth = 2.4);
    txt(canvas, 'the strip shown', 14, const Color(0xFFB71C1C), Offset(ipadL, ipadT + inp.height * ipx + 12));

    txt(canvas, 'Where the 110 x 47 measurement comes from - his drawing, zoomed', 24, Colors.black, const Offset(50, 26), bold: true);
    txt(canvas, 'His outline, his beams and his columns as they are in plan3.dxf. The two red polygons are the shapes as they are drawn: 6 vertices, sides 0.300, 1.011, 0.100, 0.302, 1.113 m.',
        17, Colors.black54, const Offset(50, 66));
    txt(canvas, 'A 30 cm thick segment about 1.11 m long with a 10 cm step, set at 8.7 degrees. The 46.9 cm is the axis-aligned box around it, not a width. His width of 30 is right.',
        17, Colors.black54, const Offset(50, 94));
    txt(canvas, 'The red rectangles are his columns as the reader held them; where the polygon is thinner than the rectangle, that difference is the error.', 16,
        const Color(0xFFB71C1C), const Offset(50, 122), bold: true);
    txt(canvas, 'Scale 1 m = 96 px. Inset: the whole floor, with the strip marked.', 15, Colors.black54, const Offset(50, 700));
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('where the 47 is, on his drawing', (tester) async {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    const cw = 1300.0, ch = 740.0;
    final key = GlobalKey();
    tester.view.physicalSize = Size(cw, ch);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
            child: CustomPaint(painter: LocP(rep, inp)))))));
    await tester.pumpAndSettle();
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    late Uint8List bytes;
    await tester.runAsync(() async {
      final img = await b.toImage(pixelRatio: 1.0);
      bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    File('/downloads/where-47.png').writeAsBytesSync(bytes);
    print('/downloads/where-47.png ${bytes.length}');
  });
}
