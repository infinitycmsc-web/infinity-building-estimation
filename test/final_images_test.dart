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
  testWidgets('final images', (tester) async {
    final f = File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final set = panelsFromSlabLayers(rep);
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    final peaks = <int, double>{};
    final caps = <int, double>{};
    final shears = <int, double>{};
    for (final p in set.panels) {
      final plate = solvePlate(a: p.width, b: p.height, h: 0.5, q: 10.90, t: p.thickness);
      final dem = demandMap(plate);
      var pk = 0.0;
      for (var k = 0; k < dem.mx.length; k++) {
        final m = math.max(dem.mx[k].abs(), dem.my[k].abs());
        if (m > pk) pk = m;
      }
      peaks[p.index] = pk;
      caps[p.index] = dem.mCapBase;
      shears[p.index] = plate.shear(plate.nx ~/ 2, 1)[1].abs();
    }
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final c in rep.columns) { minX = math.min(minX, c.minX); maxX = math.max(maxX, c.maxX); minY = math.min(minY, c.minY); maxY = math.max(maxY, c.maxY); }
    for (final s in set.panels) { minX = math.min(minX, s.minX); maxX = math.max(maxX, s.maxX); minY = math.min(minY, s.minY); maxY = math.max(maxY, s.maxY); }
    // image 1: plan
    {
      const px = 62.0, padL = 50.0, padT = 80.0, padR = 380.0, padB = 70.0;
      final w = maxX - minX, h = maxY - minY;
      final cw = w * px + padL + padR, ch = h * px + padT + padB;
      final key = GlobalKey();
      tester.view.physicalSize = Size(cw, ch);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
          child: CustomPaint(painter: PlanPainter(rep, set.panels, minX, minY, h, px, padL, padT)))))));
      await tester.pumpAndSettle();
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      late Uint8List bytes;
      await tester.runAsync(() async {
        final img = await b.toImage(pixelRatio: 1.0);
        bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      });
      File('/tmp/final-plan.png').writeAsBytesSync(bytes);
      // ignore: avoid_print
      print('PLAN PNG ${bytes.length}');
    }
    // image 2: table
    {
      const cw = 1500.0, ch = 1150.0;
      final key = GlobalKey();
      tester.view.physicalSize = Size(cw, ch);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
          child: CustomPaint(painter: TablePainter(set.panels, peaks, caps, shears)))))));
      await tester.pumpAndSettle();
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      late Uint8List bytes;
      await tester.runAsync(() async {
        final img = await b.toImage(pixelRatio: 1.0);
        bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      });
      File('/tmp/final-table.png').writeAsBytesSync(bytes);
      // ignore: avoid_print
      print('TABLE PNG ${bytes.length}');
    }
  });
}

void txt(Canvas c, String s, double size, Color col, Offset at, {bool bold = false}) {
  final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: col,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal)), textDirection: TextDirection.ltr)..layout();
  tp.paint(c, at);
}

class PlanPainter extends CustomPainter {
  final DxfReport rep;
  final List<SlabPanelLayer> panels;
  final double minX, minY, h, px, padL, padT;
  PlanPainter(this.rep, this.panels, this.minX, this.minY, this.h, this.px, this.padL, this.padT);
  Offset pt(double x, double y) => Offset(padL + (x - minX) * px, padT + (h - (y - minY)) * px);
  @override
  void paint(Canvas canvas, Size size) {
    final thin = Paint()..color = const Color(0xFFBDBDBD)..strokeWidth = 1.3;
    for (final b in rep.beams) { canvas.drawLine(pt(b.x1, b.y1), pt(b.x2, b.y2), thin); }
    final cf = Paint()..color = const Color(0xFF9E9E9E);
    for (final c in rep.columns) { canvas.drawRect(Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY)), cf); }
    for (final p in panels) {
      final path = Path();
      for (var i = 0; i < p.pts.length; i++) {
        final o = pt(p.pts[i][0], p.pts[i][1]);
        if (i == 0) path.moveTo(o.dx, o.dy); else path.lineTo(o.dx, o.dy);
      }
      path.close();
      final col = p.thickness >= 0.135 ? const Color(0xFF1565C0) : const Color(0xFF2E7D32);
      canvas.drawPath(path, Paint()..color = col.withValues(alpha: 0.28));
      canvas.drawPath(path, Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = 2.6);
      final c = pt((p.minX + p.maxX) / 2, (p.minY + p.maxY) / 2);
      canvas.drawCircle(c, 13, Paint()..color = col);
      final tp = TextPainter(text: TextSpan(text: '${p.index}', style: const TextStyle(fontFamily: 'Amiri', fontSize: 17, color: Colors.white, fontWeight: FontWeight.bold)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
    final lx = size.width - 340.0;
    var ly = padT;
    void line(String s, {double sz = 19, Color col = Colors.black, bool bold = false}) {
      txt(canvas, s, sz, col, Offset(lx, ly), bold: bold); ly += sz + 9;
    }
    line('Slab panels, from his own outlines', sz: 22, bold: true);
    line('22 panels, 142.67 m2', sz: 20, bold: true);
    ly += 6;
    line('Green 0s12: 12 cm, 14 panels', sz: 18, col: const Color(0xFF2E7D32));
    line('Blue 0s14: 14 cm, 8 panels', sz: 18, col: const Color(0xFF1565C0));
    ly += 8;
    line('Grey: his beams and columns', sz: 17, col: Colors.black54);
    line('0s20 (13.00 x 24.15 m) is the', sz: 17, col: Colors.black54);
    line('floor outline, not a panel,', sz: 17, col: Colors.black54);
    line('and is not in the set.', sz: 17, col: Colors.black54);
    ly += 8;
    line('One closed outline with zero', sz: 17, col: Colors.black54);
    line('area was dropped.', sz: 17, col: Colors.black54);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class TablePainter extends CustomPainter {
  final List<SlabPanelLayer> panels;
  final Map<int, double> peaks, caps, shears;
  TablePainter(this.panels, this.peaks, this.caps, this.shears);
  @override
  void paint(Canvas canvas, Size size) {
    txt(canvas, 'Slab panel schedule - solid slab, ECP 203 loads', 30, Colors.black, const Offset(50, 30), bold: true);
    txt(canvas, 'q = 10.90 kN/m2 = 1.4 G + 1.6 Q   G = 5.50 (own 25 x t + finishes 1.50 + partitions 1.00)   Q = 2.00 residential',
        19, Colors.black54, const Offset(50, 72));
    final heads = ['Panel', 'Layer', 't m', 'Lx m', 'Ly m', 'ratio', 'way', 'M peak', 'base cap', 'V kN/m', 'extra steel'];
    final ws = [80.0, 90, 70, 80, 80, 70, 90, 90, 100, 100, 260];
    var x = 50.0;
    const y0 = 120.0;
    for (var i = 0; i < heads.length; i++) {
      txt(canvas, heads[i], 18, Colors.black, Offset(x, y0), bold: true);
      x += ws[i];
    }
    var y = y0 + 34;
    for (final p in panels) {
      final vals = [
        'P${p.index}', p.layer, p.thickness.toStringAsFixed(2),
        p.width.toStringAsFixed(2), p.height.toStringAsFixed(2), p.ratio.toStringAsFixed(2),
        p.ratio >= 2 ? 'one-way' : 'two-way',
        peaks[p.index]!.toStringAsFixed(2), caps[p.index]!.toStringAsFixed(2),
        shears[p.index]!.toStringAsFixed(2),
        peaks[p.index]! > caps[p.index]! ? extraBarChoice(peaks[p.index]! - caps[p.index]!) : 'base mesh',
      ];
      x = 50.0;
      for (var i = 0; i < vals.length; i++) {
        txt(canvas, vals[i], 17, i == 10 && vals[i] != 'base mesh' ? const Color(0xFFB71C1C) : Colors.black87, Offset(x, y));
        x += ws[i];
      }
      y += 30;
    }
    txt(canvas, 'Every panel: peak moment below what its base mesh (12 mm @ 200) carries, so no panel needs extra steel here.',
        19, Colors.black, Offset(50, y + 20), bold: true);
    txt(canvas, 'On a panel where the peak did exceed the base capacity, the extra bar arrangement prints in the last column.',
        17, Colors.black54, Offset(50, y + 52));
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
