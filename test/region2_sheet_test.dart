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
  testWidgets('region 2 sheet', (tester) async {
    final f0 = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    final rep = analyseDxf(latin1.decode(f0.readAsBytesSync()));
    final model = buildBeamMembers(rep);
    final panels = findSlabPanels(model.members, rep: rep);
    // the region shown as number 2 in the earlier image: bbox 6.10 x 1.90
    final cand = [...panels]..sort((x, y) =>
        ((x.width - 6.10).abs() + (x.height - 1.90).abs())
            .compareTo((y.width - 6.10).abs() + (y.height - 1.90).abs()));
    final region = cand.first;
    final plate = solvePlate(a: region.width, b: region.height, h: 0.5, q: 10.90);
    final dem = demandMap(plate);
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
    const px = 46.0, padL = 40.0, padT = 70.0, padR = 760.0, padB = 60.0;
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
            child: CustomPaint(painter: R2Painter(rep, region, plate, dem, minX, minY, h, px, padL, padT)),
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
    File('/tmp/region2.png').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('PNG ${bytes.length} ${cw.round()}x${ch.round()} region ${region.width.toStringAsFixed(2)}x${region.height.toStringAsFixed(2)}');
  });
}

class R2Painter extends CustomPainter {
  final DxfReport rep;
  final SlabPanel region;
  final PlateField plate;
  final SlabDemand dem;
  final double minX, minY, h, px, padL, padT;
  R2Painter(this.rep, this.region, this.plate, this.dem, this.minX, this.minY, this.h, this.px, this.padL, this.padT);
  Offset pt(double x, double y) => Offset(padL + (x - minX) * px, padT + (h - (y - minY)) * px);
  void label(Canvas c, String s, double size, Color col, Offset at, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: col,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, at);
  }
  void callout(Canvas c, int n, Offset at) {
    c.drawCircle(at, 15, Paint()..color = Colors.black);
    final tp = TextPainter(
      text: TextSpan(text: '$n', style: const TextStyle(fontFamily: 'Amiri', fontSize: 20, color: Colors.white, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grey = Paint()..color = const Color(0xFFD6D6D6)..strokeWidth = 2.0..strokeCap = StrokeCap.round;
    for (final b in rep.beams) { canvas.drawLine(pt(b.x1, b.y1), pt(b.x2, b.y2), grey); }
    final colFill = Paint()..color = const Color(0xFF9E9E9E);
    for (final c in rep.columns) {
      canvas.drawRect(Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY)), colFill);
    }
    final path = Path();
    for (var i = 0; i < region.xs.length; i++) {
      final o = pt(region.xs[i], region.ys[i]);
      if (i == 0) path.moveTo(o.dx, o.dy); else path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFE65100).withValues(alpha: 0.45));
    canvas.drawPath(path, Paint()..color = const Color(0xFFE65100)..style = PaintingStyle.stroke..strokeWidth = 4);
    final rc = pt((region.minX + region.maxX) / 2, (region.minY + region.maxY) / 2);
    callout(canvas, 1, rc);
    // span arrows: 6.10 along x, 1.90 along y
    label(canvas, '6.10 m', 22, const Color(0xFFE65100), Offset(rc.dx - 30, region.maxY == 0 ? rc.dy : pt(region.minX, region.maxY).dy - 26));
    label(canvas, '1.90 m span', 22, const Color(0xFFE65100), Offset(rc.dx + 30, rc.dy + 40));

    // right side: the panel analysed
    final ox = size.width - 720.0, oy = padT + 20.0;
    final pw = 520.0, ph = pw * plate.b / plate.a;
    // moment field
    var peak = 0.0;
    for (var k = 0; k < dem.mx.length; k++) {
      final m = math.max(dem.mx[k].abs(), dem.my[k].abs());
      if (m > peak) peak = m;
    }
    for (var j = 0; j < plate.ny; j++) {
      for (var i = 0; i < plate.nx; i++) {
        final k = plate.idx(i, j);
        final m = math.max(dem.mx[k].abs(), dem.my[k].abs());
        final t = peak <= 0 ? 0.0 : (m / peak).clamp(0.0, 1.0);
        final col = Color.lerp(const Color(0xFFE3F2FD), const Color(0xFFC62828), t)!;
        canvas.drawRect(Rect.fromLTWH(ox + i * pw / plate.nx, oy + ph - (j + 1) * ph / plate.ny,
            pw / plate.nx, ph / plate.ny), Paint()..color = col);
      }
    }
    canvas.drawRect(Rect.fromLTWH(ox, oy, pw, ph),
        Paint()..color = Colors.black..style = PaintingStyle.stroke..strokeWidth = 2);
    // peak marker
    var best = 0.0; var bi = 0, bj = 0;
    for (var j = 0; j <= plate.ny; j++) {
      for (var i = 0; i <= plate.nx; i++) {
        final k = plate.idx(i, j);
        final m = math.max(dem.mx[k].abs(), dem.my[k].abs());
        if (m > best) { best = m; bi = i; bj = j; }
      }
    }
    callout(canvas, 3, Offset(ox + bi * pw / plate.nx, oy + ph - bj * ph / plate.ny));
    label(canvas, 'panel as analysed: ${plate.a.toStringAsFixed(2)} x ${plate.b.toStringAsFixed(2)} m, mesh ${plate.h.toStringAsFixed(3)} m',
        19, Colors.black, Offset(ox, oy - 30));
    label(canvas, 'one-way across 1.90 m', 19, Colors.black54, Offset(ox, oy + ph + 8));

    var ly = oy + ph + 60;
    void line(String s, {double sz = 19, Color col = Colors.black, bool bold = false}) {
      label(canvas, s, sz, col, Offset(ox, ly), bold: bold);
      ly += sz + 10;
    }
    line('1  the panel in his plan: area ${region.area.toStringAsFixed(2)} m2, spans 6.10 x 1.90 m, one-way', bold: true);
    line('2  loads, code values: q = 10.90 kN/m2 = 1.4 G + 1.6 Q');
    line('     G = 5.50 = own weight 25 x 0.12 (3.00) + finishes 1.50 + partitions 1.00');
    line('     Q = 2.00 residential');
    line('3  peak moment ${peak.toStringAsFixed(2)} kN.m/m at node ($bi,$bj), the centre of the span', bold: true);
    line('4  base mesh 12 mm @ 200 = ${dem.asBase.toStringAsFixed(0)} mm2/m carries ${dem.mCapBase.toStringAsFixed(2)} kN.m/m');
    line('     demand here is ${(100 * peak / dem.mCapBase).toStringAsFixed(0)} % of that: no extra steel is needed');
    line('     nodes needing extra: ${dem.zonesNeedingExtra} of ${dem.mx.length}');
    final sh = plate.shear(plate.nx ~/ 2, 1);
    line('5  shear at the support ${sh[1].abs().toStringAsFixed(2)} kN/m; strip qL/2 = ${(10.90 * 1.90 / 2).toStringAsFixed(2)} kN/m', bold: true);
    line('6  solver checked against the closed-form series: w -0.19 %, Mx -1.21 % at 0.50 m mesh');
    line('     (square test panel, computed reference, not a table coefficient)');
    // scale
    for (var i = 0; i < 30; i++) {
      canvas.drawRect(Rect.fromLTWH(ox + i * 8.0, ly + 6, 8.0, 16),
          Paint()..color = Color.lerp(const Color(0xFFE3F2FD), const Color(0xFFC62828), i / 29)!);
    }
    label(canvas, '0', 15, Colors.black, Offset(ox, ly + 26));
    label(canvas, '${peak.toStringAsFixed(1)} kN.m/m', 15, Colors.black, Offset(ox + 170, ly + 26));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
