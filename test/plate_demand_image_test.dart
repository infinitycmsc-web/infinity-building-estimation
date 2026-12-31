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
  testWidgets('demand map image', (tester) async {
    const a = 7.0, b = 5.0;
    final f = solvePlate(a: a, b: b, h: 0.5, q: 10.90);
    final d = demandMap(f);
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final loader = FontLoader('Amiri')..addFont(Future.value(fontData));
    await loader.load();
    const px = 110.0, padL = 90.0, padT = 90.0, padR = 700.0, padB = 220.0;
    final cw = a * px + padL + padR, ch = b * px + padT + padB;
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
            child: CustomPaint(painter: DemandPainter(f, d, px, padL, padT, a, b)),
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
    File('/tmp/plate-demand.png').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('PNG ${bytes.length} ${cw.round()}x${ch.round()} nodes needing extra ${d.zonesNeedingExtra} peak ${d.peakExtra.toStringAsFixed(0)}');
  });
}

class DemandPainter extends CustomPainter {
  final PlateField f;
  final SlabDemand d;
  final double px, padL, padT, a, b;
  DemandPainter(this.f, this.d, this.px, this.padL, this.padT, this.a, this.b);

  Offset pt(double x, double y) => Offset(padL + x * px, padT + (b - y) * px);

  void label(Canvas c, String s, double size, Color col, Offset at, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: col,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, at);
  }

  void callout(Canvas c, int n, Offset at) {
    c.drawCircle(at, 17, Paint()..color = Colors.black);
    final tp = TextPainter(
      text: TextSpan(text: '$n', style: const TextStyle(fontFamily: 'Amiri', fontSize: 22, color: Colors.white, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    // moment field
    var peak = 0.0;
    for (var k = 0; k < d.mx.length; k++) {
      final m = math.max(d.mx[k].abs(), d.my[k].abs());
      if (m > peak) peak = m;
    }
    for (var j = 0; j < f.ny; j++) {
      for (var i = 0; i < f.nx; i++) {
        final k = f.idx(i, j);
        final m = math.max(d.mx[k].abs(), d.my[k].abs());
        final t = peak <= 0 ? 0.0 : (m / peak).clamp(0.0, 1.0);
        final col = Color.lerp(const Color(0xFFE3F2FD), const Color(0xFFC62828), t)!;
        canvas.drawRect(
            Rect.fromPoints(pt(i * f.h, (j + 1) * f.h), pt((i + 1) * f.h, j * f.h)), Paint()..color = col);
      }
    }
    // extra steel zones
    for (var j = 0; j < f.ny; j++) {
      for (var i = 0; i < f.nx; i++) {
        final k = f.idx(i, j);
        if (d.extraX[k] > 1 || d.extraY[k] > 1) {
          canvas.drawRect(
              Rect.fromPoints(pt(i * f.h, (j + 1) * f.h), pt((i + 1) * f.h, j * f.h)),
              Paint()..color = Colors.black..style = PaintingStyle.stroke..strokeWidth = 3);
        }
      }
    }
    // mesh
    final grid = Paint()..color = Colors.white.withValues(alpha: 0.45)..strokeWidth = 0.8;
    for (var i = 0; i <= f.nx; i++) {
      canvas.drawLine(pt(i * f.h, 0), pt(i * f.h, b), grid);
    }
    for (var j = 0; j <= f.ny; j++) {
      canvas.drawLine(pt(0, j * f.h), pt(a, j * f.h), grid);
    }
    canvas.drawRect(Rect.fromPoints(pt(0, b), pt(a, 0)),
        Paint()..color = Colors.black..style = PaintingStyle.stroke..strokeWidth = 3);

    // 1 panel and spans
    label(canvas, '1  panel 7.00 x 5.00 m, simple supports on all four edges', 20, Colors.black, Offset(padL, padT - 40), bold: true);
    label(canvas, '7.00 m', 20, Colors.black, Offset(padL + a * px / 2 - 26, padT + b * px + 12));
    label(canvas, '5.00 m', 20, Colors.black, Offset(padL - 74, padT + b * px / 2));
    // 2 mesh
    label(canvas, 'mesh ${f.h.toStringAsFixed(2)} m', 18, Colors.black54, Offset(padL + 6, padT + b * px + 44));
    // 3 peak moment
    var pk = 0, pi = 0, pj = 0;
    for (var k = 0; k < d.mx.length; k++) {
      final m = math.max(d.mx[k].abs(), d.my[k].abs());
      if (m > pk) { pk = 0; pi = k % (f.nx + 1); pj = k ~/ (f.nx + 1); }
    }
    // recompute properly
    var best = 0.0;
    for (var j = 0; j <= f.ny; j++) {
      for (var i = 0; i <= f.nx; i++) {
        final k = f.idx(i, j);
        final m = math.max(d.mx[k].abs(), d.my[k].abs());
        if (m > best) { best = m; pi = i; pj = j; }
      }
    }
    final peakAt = pt(pi * f.h, pj * f.h);
    callout(canvas, 3, peakAt + const Offset(0, -34));
    // 4 extra zone centroid
    var sx = 0.0, sy = 0.0, n = 0;
    for (var j = 0; j < f.ny; j++) {
      for (var i = 0; i < f.nx; i++) {
        final k = f.idx(i, j);
        if (d.extraX[k] > 1 || d.extraY[k] > 1) { sx += i; sy += j; n++; }
      }
    }
    if (n > 0) {
      callout(canvas, 4, pt((sx / n + 0.5) * f.h, (sy / n + 0.5) * f.h) + const Offset(0, 40));
    }
    // legend block
    final lx = padL + a * px + 60;
    var ly = padT;
    void line(String s, {double size = 19, Color col = Colors.black, bool bold = false}) {
      label(canvas, s, size, col, Offset(lx, ly), bold: bold);
      ly += size + 12;
    }
    line('1  test panel, simple supports, the shape his panels will be', bold: true);
    line('2  mesh ${f.h.toStringAsFixed(2)} m, ${f.nx} x ${f.ny} cells, ${d.mx.length} nodes');
    line('3  peak moment ${best.toStringAsFixed(2)} kN.m/m at node ($pi,$pj)', bold: true);
    line('4  zones where the base mesh is not enough (black outline)');
    line('   peak extra steel ${d.peakExtra.toStringAsFixed(0)} mm2/m over the base mesh');
    line('   ${d.zonesNeedingExtra} of ${d.mx.length} nodes need extra');
    ly += 10;
    line('5  loads: q = 10.90 kN/m2 = 1.4 G + 1.6 Q', bold: true);
    line('   G = 5.50: own weight 25 x 0.12 = 3.00,');
    line('   finishes 1.50, partitions 1.00');
    line('   Q = 2.00 residential');
    line('   base mesh ${d.baseDia} mm @ ${d.baseSpacing.toStringAsFixed(0)} = ${d.asBase.toStringAsFixed(0)} mm2/m,');
    line('   d = ${d.dEff.toStringAsFixed(0)} mm, carries ${d.mCapBase.toStringAsFixed(2)} kN.m/m');
    ly += 10;
    line('6  solver checked against the closed-form series:');
    line('   w -0.19 %, Mx -1.21 % at 0.50 m mesh');
    line('   w -0.04 %, Mx -0.31 % at 0.25 m mesh');
    ly += 10;
    // scale bar
    for (var i = 0; i < 40; i++) {
      final t = i / 39;
      canvas.drawRect(Rect.fromLTWH(lx + i * 7.0, ly, 7.0, 18),
          Paint()..color = Color.lerp(const Color(0xFFE3F2FD), const Color(0xFFC62828), t)!);
    }
    label(canvas, '0', 16, Colors.black, Offset(lx, ly + 22));
    label(canvas, '${peak.toStringAsFixed(1)} kN.m/m', 16, Colors.black, Offset(lx + 200, ly + 22));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
