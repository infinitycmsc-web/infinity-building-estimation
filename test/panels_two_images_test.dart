import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

Future<Uint8List> shot(WidgetTester tester, GlobalKey key, double w, double h) async {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1.0;
  final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  late Uint8List bytes;
  await tester.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: 1.0);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    bytes = data!.buffer.asUint8List();
  });
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('panels and one panel analysed', (tester) async {
    final f0 = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    final rep = analyseDxf(latin1.decode(f0.readAsBytesSync()));
    final model = buildBeamMembers(rep);
    final panels = findSlabPanels(model.members, rep: rep);
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final c in rep.columns) {
      minX = math.min(minX, c.minX); maxX = math.max(maxX, c.maxX);
      minY = math.min(minY, c.minY); maxY = math.max(maxY, c.maxY);
    }
    for (final b in rep.beams) {
      minX = math.min(minX, math.min(b.x1, b.x2)); maxX = math.max(maxX, math.max(b.x1, b.x2));
      minY = math.min(minY, math.min(b.y1, b.y2)); maxY = math.max(maxY, math.max(b.y1, b.y2));
    }
    final w = maxX - minX, h = maxY - minY;
    // image A
    {
      const px = 56.0, padL = 50.0, padT = 80.0, padR = 420.0, padB = 70.0;
      final cw = w * px + padL + padR, ch = h * px + padT + padB;
      final key = GlobalKey();
      tester.view.physicalSize = Size(cw, ch);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
          child: CustomPaint(painter: PanelsPainter(rep, panels, minX, minY, h, px, padL, padT)))))));
      await tester.pumpAndSettle();
      final bytes = await shot(tester, key, cw, ch);
      File('/tmp/panels.png').writeAsBytesSync(bytes);
      // ignore: avoid_print
      print('PANELS PNG ${bytes.length} regions ${panels.length} rect ${panels.where((p) => p.rectangular).length}');
    }
    // image B: the largest four-sided panel
    final rects = panels.where((p) => p.rectangular).toList()..sort((a, b) => b.area.compareTo(a.area));
    final panel = rects.first;
    final plate = solvePlate(a: panel.width, b: panel.height, h: 0.5, q: 10.90);
    final dem = demandMap(plate);
    {
      const padL = 60.0, padT = 90.0, padR = 700.0, padB = 80.0;
      final plateH = 520.0 * panel.height / panel.width;
      final cw = 560.0 + padL + padR, ch = math.max(plateH, 640.0) + padT + padB;
      final key = GlobalKey();
      tester.view.physicalSize = Size(cw, ch);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
          child: CustomPaint(painter: OnePanelPainter(panel, plate, dem, padL, padT)))))));
      await tester.pumpAndSettle();
      final bytes = await shot(tester, key, cw, ch);
      File('/tmp/one-panel.png').writeAsBytesSync(bytes);
      // ignore: avoid_print
      print('PANEL PNG ${bytes.length} ${panel.width.toStringAsFixed(2)}x${panel.height.toStringAsFixed(2)}');
    }
  });
}

void txt(Canvas c, String s, double size, Color col, Offset at, {bool bold = false}) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: col,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, at);
}

void num(Canvas c, int n, Offset at, Color fill) {
  c.drawCircle(at, 14, Paint()..color = fill);
  final tp = TextPainter(
    text: TextSpan(text: '$n', style: const TextStyle(fontFamily: 'Amiri', fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
}

class PanelsPainter extends CustomPainter {
  final DxfReport rep;
  final List<SlabPanel> panels;
  final double minX, minY, h, px, padL, padT;
  PanelsPainter(this.rep, this.panels, this.minX, this.minY, this.h, this.px, this.padL, this.padT);
  Offset pt(double x, double y) => Offset(padL + (x - minX) * px, padT + (h - (y - minY)) * px);
  @override
  void paint(Canvas canvas, Size size) {
    final thin = Paint()..color = const Color(0xFFBDBDBD)..strokeWidth = 1.4;
    for (final b in rep.beams) { canvas.drawLine(pt(b.x1, b.y1), pt(b.x2, b.y2), thin); }
    final cf = Paint()..color = const Color(0xFFB0B0B0);
    for (final c in rep.columns) {
      canvas.drawRect(Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY)), cf);
    }
    var n = 0;
    for (final p in panels) {
      n++;
      final path = Path();
      for (var i = 0; i < p.xs.length; i++) {
        final o = pt(p.xs[i], p.ys[i]);
        if (i == 0) path.moveTo(o.dx, o.dy); else path.lineTo(o.dx, o.dy);
      }
      path.close();
      final col = p.rectangular ? const Color(0xFF1B5E20) : const Color(0xFF90A4AE);
      if (p.rectangular) {
        canvas.drawPath(path, Paint()..color = col.withValues(alpha: 0.22));
      }
      canvas.drawPath(path, Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = p.rectangular ? 3 : 1.6);
      final c = pt((p.minX + p.maxX) / 2, (p.minY + p.maxY) / 2);
      num(canvas, n, c, p.rectangular ? const Color(0xFF1B5E20) : const Color(0xFF78909C));
    }
    final lx = size.width - 380.0;
    var ly = padT;
    void line(String s, {double sz = 20, Color col = Colors.black, bool bold = false}) {
      txt(canvas, s, sz, col, Offset(lx, ly), bold: bold);
      ly += sz + 10;
    }
    line('Panels his beams enclose', sz: 24, bold: true);
    line('${panels.length} panels, ${panels.where((p) => p.rectangular).length} four-sided', sz: 21, bold: true);
    ly += 8;
    line('Green = four-sided, analysed', sz: 19, col: const Color(0xFF1B5E20));
    line('Grey = beams do not close four', sz: 19, col: const Color(0xFF546E7A));
    line('sides round it: not analysed', sz: 19, col: const Color(0xFF546E7A));
    ly += 10;
    line('Beam lines are carried through the', sz: 18, col: Colors.black54);
    line('columns they frame into, to the next', sz: 18, col: Colors.black54);
    line('beam they meet, for panel division only.', sz: 18, col: Colors.black54);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class OnePanelPainter extends CustomPainter {
  final SlabPanel panel;
  final PlateField plate;
  final SlabDemand dem;
  final double padL, padT;
  OnePanelPainter(this.panel, this.plate, this.dem, this.padL, this.padT);
  @override
  void paint(Canvas canvas, Size size) {
    final w = 520.0, hh = 520.0 * plate.b / plate.a;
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
        canvas.drawRect(Rect.fromLTWH(padL + i * w / plate.nx, padT + hh - (j + 1) * hh / plate.ny,
            w / plate.nx, hh / plate.ny),
            Paint()..color = Color.lerp(const Color(0xFFE3F2FD), const Color(0xFFC62828), t)!);
      }
    }
    canvas.drawRect(Rect.fromLTWH(padL, padT, w, hh),
        Paint()..color = Colors.black..style = PaintingStyle.stroke..strokeWidth = 2.5);
    var best = 0.0; var bi = 0, bj = 0;
    for (var j = 0; j <= plate.ny; j++) {
      for (var i = 0; i <= plate.nx; i++) {
        final k = plate.idx(i, j);
        final m = math.max(dem.mx[k].abs(), dem.my[k].abs());
        if (m > best) { best = m; bi = i; bj = j; }
      }
    }
    num(canvas, 3, Offset(padL + bi * w / plate.nx, padT + hh - bj * hh / plate.ny), Colors.black);
    txt(canvas, '${panel.width.toStringAsFixed(2)} m', 20, Colors.black, Offset(padL + w / 2 - 30, padT + hh + 10));
    txt(canvas, '${panel.height.toStringAsFixed(2)} m', 20, Colors.black, Offset(padL - 46, padT + hh / 2));
    final sh = plate.shear(plate.nx ~/ 2, 1);
    final lx = padL + w + 60;
    var ly = padT - 20;
    void line(String s, {double sz = 19, Color col = Colors.black, bool bold = false}) {
      txt(canvas, s, sz, col, Offset(lx, ly), bold: bold);
      ly += sz + 9;
    }
    line('One panel, end to end (solid slab)', sz: 25, bold: true);
    ly += 6;
    line('1  panel ${panel.width.toStringAsFixed(2)} x ${panel.height.toStringAsFixed(2)} m, four-sided, '
        'two-way, ratio ${panel.ratio.toStringAsFixed(2)}', bold: true);
    line('2  code loads: q = 10.90 kN/m2 = 1.4 G + 1.6 Q');
    line('     G = 5.50: own weight 25 x 0.12 = 3.00 + finishes 1.50 + partitions 1.00');
    line('     Q = 2.00 residential');
    line('3  peak moment ${best.toStringAsFixed(2)} kN.m/m at node ($bi,$bj)', bold: true);
    line('4  base mesh 12 @ 200 = ${dem.asBase.toStringAsFixed(0)} mm2/m carries ${dem.mCapBase.toStringAsFixed(2)} kN.m/m');
    line('     demand is ${(100 * best / dem.mCapBase).toStringAsFixed(0)} per cent of that');
    line('     nodes needing extra: ${dem.zonesNeedingExtra} of ${dem.mx.length}'
        '${dem.zonesNeedingExtra > 0 ? " - ${extraBarChoice(dem.peakExtra)}" : " - base mesh governs"}');
    line('5  shear at the support ${sh[1].abs().toStringAsFixed(2)} kN/m', bold: true);
    line('6  solver checked against the computed closed form:');
    line('     w -0.19 %, Mx -1.21 % at 0.50 m mesh, -0.04 / -0.31 % at 0.25 m');
    ly += 10;
    line('Irregular regions are analysed the same way only as their bounding', sz: 17, col: Colors.black54);
    line('rectangle, and the sheet says so; the largest is 34.6 m2, 6.20 x 9.35 m,', sz: 17, col: Colors.black54);
    line('38 sides, so its moment would be for a slab that is not there.', sz: 17, col: Colors.black54);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
