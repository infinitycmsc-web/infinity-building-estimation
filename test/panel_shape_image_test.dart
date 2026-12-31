import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('panel shape image', (tester) async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final model = buildBeamMembers(rep);
    final panels = findSlabPanels(model.members, rep: rep);
    // the two clearest non-rectangular regions: lowest fill ratio first
    final sorted = [...panels]..sort((a, b) => (a.area / (a.width * a.height)).compareTo(b.area / (b.width * b.height)));
    final pick = [sorted[0], sorted[1]];
    for (final p in pick) {
      // ignore: avoid_print
      print('PICK P${p.index} area ${p.area.toStringAsFixed(2)} bbox ${p.width.toStringAsFixed(2)}x${p.height.toStringAsFixed(2)} '
          'fill ${(p.area / (p.width * p.height)).toStringAsFixed(2)} sides ${p.sides} ratio ${p.ratio.toStringAsFixed(2)}');
      final vs = <String>[];
      for (var i = 0; i < p.xs.length; i++) {
        vs.add('(${p.xs[i].toStringAsFixed(2)},${p.ys[i].toStringAsFixed(2)})');
      }
      // ignore: avoid_print
      print('   vertices ${vs.join(" ")}');
    }
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final loader = FontLoader('Amiri')..addFont(Future.value(fontData));
    await loader.load();
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final c in rep.columns) {
      minX = math.min(minX, c.minX); maxX = math.max(maxX, c.maxX);
      minY = math.min(minY, c.minY); maxY = math.max(maxY, c.maxY);
    }
    for (final b in rep.beams) {
      minX = math.min(minX, math.min(b.x1, b.x2)); maxX = math.max(maxX, math.max(b.x1, b.x2));
      minY = math.min(minY, math.min(b.y1, b.y2)); maxY = math.max(maxY, math.max(b.y1, b.y2));
    }
    const px = 92.0, padL = 70.0, padT = 80.0, padR = 700.0, padB = 90.0;
    final w = maxX - minX, h = maxY - minY;
    final cw = w * px + padL + padR, ch = h * px + padT + padB;
    final key = GlobalKey();
    tester.view.physicalSize = Size(cw, ch);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Container(width: cw, height: ch, color: Colors.white,
            child: CustomPaint(painter: ShapePainter(rep, pick, minX, minY, h, px, padL, padT)),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    late Uint8List bytes;
    await tester.runAsync(() async {
      final img = await boundary.toImage(pixelRatio: 1.0);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      bytes = data!.buffer.asUint8List();
    });
    File('/tmp/panel-shape.png').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('PNG ${bytes.length} ${cw.round()}x${ch.round()}');
  });
}

class ShapePainter extends CustomPainter {
  final DxfReport rep;
  final List<SlabPanel> pick;
  final double minX, minY, h, px, padL, padT;
  ShapePainter(this.rep, this.pick, this.minX, this.minY, this.h, this.px, this.padL, this.padT);
  Offset pt(double x, double y) => Offset(padL + (x - minX) * px, padT + (h - (y - minY)) * px);
  void label(Canvas c, String s, double size, Color col, Offset at, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: col,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // his plan, greyed
    final grey = Paint()..color = const Color(0xFFCFCFCF)..strokeWidth = 3.0..strokeCap = StrokeCap.round;
    for (final b in rep.beams) {
      canvas.drawLine(pt(b.x1, b.y1), pt(b.x2, b.y2), grey);
    }
    final colFill = Paint()..color = const Color(0xFF9E9E9E);
    for (final c in rep.columns) {
      canvas.drawRect(Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY)), colFill);
    }
    final cols = [const Color(0xFF1565C0), const Color(0xFFE65100)];
    for (var k = 0; k < pick.length; k++) {
      final p = pick[k];
      final path = Path();
      for (var i = 0; i < p.xs.length; i++) {
        final o = pt(p.xs[i], p.ys[i]);
        if (i == 0) path.moveTo(o.dx, o.dy); else path.lineTo(o.dx, o.dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = cols[k].withValues(alpha: 0.42));
      canvas.drawPath(path, Paint()..color = cols[k]..style = PaintingStyle.stroke..strokeWidth = 4);
      // bounding rectangle
      canvas.drawRect(Rect.fromPoints(pt(p.minX, p.maxY), pt(p.maxX, p.minY)),
          Paint()..color = cols[k]..style = PaintingStyle.stroke..strokeWidth = 2);
      final c = pt((p.minX + p.maxX) / 2, (p.minY + p.maxY) / 2);
      canvas.drawCircle(c, 20, Paint()..color = cols[k]);
      final tp = TextPainter(
        text: TextSpan(text: '${k + 1}', style: const TextStyle(fontFamily: 'Amiri', fontSize: 26, color: Colors.white, fontWeight: FontWeight.bold)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
    // side panel
    final lx = size.width - 640.0;
    var ly = padT - 30;
    void line(String s, {double sz = 20, Color col = Colors.black, bool bold = false, double gap = 12}) {
      label(canvas, s, sz, col, Offset(lx, ly), bold: bold);
      ly += sz + gap;
    }
    line('The regions his beams enclose', sz: 26, bold: true, gap: 18);
    for (var k = 0; k < pick.length; k++) {
      final p = pick[k];
      final fill = p.area / (p.width * p.height);
      line('${k + 1}   area ${p.area.toStringAsFixed(2)} m2', sz: 22, col: cols[k], bold: true);
      line('     bounding rectangle ${p.width.toStringAsFixed(2)} x ${p.height.toStringAsFixed(2)} m');
      line('     it fills ${(fill * 100).toStringAsFixed(0)} % of that rectangle');
      line('     sides ${p.sides}, so not a rectangle');
      line('     if taken as the rectangle: ${p.width.toStringAsFixed(2)} x ${p.height.toStringAsFixed(2)} m, '
          'ratio ${p.ratio.toStringAsFixed(2)}, ${p.ratio >= 2 ? "one-way" : "two-way"}', gap: 20);
    }
    line('Grey = his beams and columns as drawn.', sz: 18, col: Colors.black54, gap: 10);
    line('Coloured = the closed region the beams enclose.', sz: 18, col: Colors.black54, gap: 10);
    line('Thin outline = its bounding rectangle.', sz: 18, col: Colors.black54, gap: 22);
    line('A panel is a rectangle only if the region is one.', sz: 18, col: Colors.black54);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
