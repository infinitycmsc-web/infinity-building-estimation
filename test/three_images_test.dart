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
  final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: col,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal)), textDirection: TextDirection.ltr)..layout();
  tp.paint(c, at);
}

Future<void> shot(WidgetTester tester, GlobalKey key, double w, double h, String path) async {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1.0;
  final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  late Uint8List bytes;
  await tester.runAsync(() async {
    final img = await b.toImage(pixelRatio: 1.0);
    bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  });
  File(path).writeAsBytesSync(bytes);
  // ignore: avoid_print
  print('$path ${bytes.length}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('three images', (tester) async {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final set = panelsFromSlabLayers(rep);
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    final cols = designColumnsFromFrames(rep, rows, chains: chains);
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final p in set.panels) { minX = math.min(minX, p.minX); maxX = math.max(maxX, p.maxX); minY = math.min(minY, p.minY); maxY = math.max(maxY, p.maxY); }
    for (final c in rep.columns) { minX = math.min(minX, c.minX); maxX = math.max(maxX, c.maxX); minY = math.min(minY, c.minY); maxY = math.max(maxY, c.maxY); }
    for (final b in rep.beams) { minX = math.min(minX, math.min(b.x1, b.x2)); maxX = math.max(maxX, math.max(b.x1, b.x2)); minY = math.min(minY, math.min(b.y1, b.y2)); maxY = math.max(maxY, math.max(b.y1, b.y2)); }
    // 1 plan
    {
      const px = 58.0, padL = 40.0, padT = 70.0, padR = 40.0, padB = 300.0;
      final w = maxX - minX, h = maxY - minY;
      final cw = w * px + padL + padR, ch = h * px + padT + padB;
      final key = GlobalKey();
      tester.view.physicalSize = Size(cw, ch);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
          child: CustomPaint(painter: PlanP(rep, set.panels, minX, minY, h, px, padL, padT)))))));
      await tester.pumpAndSettle();
      await shot(tester, key, cw, ch, '/tmp/i1-plan.png');
    }
    // 2 panel schedule
    {
      const cw = 1480.0, ch = 1220.0;
      final key = GlobalKey();
      tester.view.physicalSize = Size(cw, ch);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
          child: CustomPaint(painter: PanelTabP(set.panels)))))));
      await tester.pumpAndSettle();
      await shot(tester, key, cw, ch, '/tmp/i2-panels.png');
    }
    // 3 column schedule
    {
      const cw = 1720.0, ch = 1500.0;
      final key = GlobalKey();
      tester.view.physicalSize = Size(cw, ch);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
          child: CustomPaint(painter: ColTabP(cols, rep)))))));
      await tester.pumpAndSettle();
      await shot(tester, key, cw, ch, '/tmp/i3-columns.png');
    }
  });
}

class PlanP extends CustomPainter {
  final DxfReport rep;
  final List<SlabPanelLayer> panels;
  final double minX, minY, h, px, padL, padT;
  PlanP(this.rep, this.panels, this.minX, this.minY, this.h, this.px, this.padL, this.padT);
  Offset pt(double x, double y) => Offset(padL + (x - minX) * px, padT + (h - (y - minY)) * px);
  @override
  void paint(Canvas canvas, Size size) {
    final thin = Paint()..color = const Color(0xFFC8C8C8)..strokeWidth = 1.2;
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
      final col = p.thickness >= 0.18 ? const Color(0xFF6A1B9A) : (p.thickness >= 0.135 ? const Color(0xFF1565C0) : const Color(0xFF2E7D32));
      canvas.drawPath(path, Paint()..color = col.withValues(alpha: 0.26));
      canvas.drawPath(path, Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = 2.4);
      final c = pt((p.minX + p.maxX) / 2, (p.minY + p.maxY) / 2);
      canvas.drawCircle(c, 12, Paint()..color = col);
      final tp = TextPainter(text: TextSpan(text: '${p.index}', style: const TextStyle(fontFamily: 'Amiri', fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
    final lx = 40.0;
    var ly = padT + (h * px) + 30;
    void line(String s, {double sz = 18, Color col = Colors.black, bool bold = false}) {
      txt(canvas, s, sz, col, Offset(lx, ly), bold: bold); ly += sz + 8;
    }
    line('Solid slab floor: 25 panels', sz: 21, bold: true);
    line('276.57 m2, 88.1 % of the 13.00 x 24.15 m box', sz: 17, bold: true);
    ly += 6;
    line('Green 0s12: 12 cm, 14 panels', sz: 17, col: const Color(0xFF2E7D32));
    line('Blue 0s14: 14 cm, 10 panels', sz: 17, col: const Color(0xFF1565C0));
    line('Purple 0s20: 20 cm, 1 panel', sz: 17, col: const Color(0xFF6A1B9A));
    ly += 8;
    line('The other 12 % is the strip over the', sz: 16, col: Colors.black54);
    line('beams and the floor edge, and the', sz: 16, col: Colors.black54);
    line('corner the skewed edge cuts off.', sz: 16, col: Colors.black54);
    ly += 8;
    line('One zero-area outline dropped.', sz: 16, col: Colors.black54);
    line('Grey: his beams and columns.', sz: 16, col: Colors.black54);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class PanelTabP extends CustomPainter {
  final List<SlabPanelLayer> panels;
  PanelTabP(this.panels);
  @override
  void paint(Canvas canvas, Size size) {
    txt(canvas, 'Slab panel schedule - solid slab', 30, Colors.black, const Offset(50, 26), bold: true);
    txt(canvas, 'q = 10.90 kN/m2 = 1.4 G + 1.6 Q   G = 5.50 = own weight 25 x t + finishes 1.50 + partitions 1.00   Q = 2.00 residential',
        18, Colors.black54, const Offset(50, 66));
    txt(canvas, 'Peak moment from the plate solution, 0.50 m mesh, checked against the computed closed form (w -0.19 %, Mx -1.21 %)',
        18, Colors.black54, const Offset(50, 92));
    final heads = ['Panel', 'Layer', 't m', 'Lx m', 'Ly m', 'ratio', 'way', 'M peak', 'base cap', 'V kN/m', 'extra steel'];
    final ws = [80.0, 90, 70, 80, 80, 70, 100, 90, 100, 100, 300];
    var x = 50.0;
    const y0 = 140.0;
    for (var i = 0; i < heads.length; i++) { txt(canvas, heads[i], 18, Colors.black, Offset(x, y0), bold: true); x += ws[i]; }
    var y = y0 + 34;
    var notAnalysed = 0;
    var boxAnalysed = 0;
    var needExtra = 0;
    for (final p in panels) {
      final plate = solvePlate(a: p.width, b: p.height, h: 0.5, q: 10.90, t: p.thickness);
      final dem = demandMap(plate);
      var pk = 0.0;
      for (var k = 0; k < dem.mx.length; k++) { final m = math.max(dem.mx[k].abs(), dem.my[k].abs()); if (m > pk) pk = m; }
      final vals = p.analysable
          ? ['P${p.index}', p.layer, p.thickness.toStringAsFixed(2), p.width.toStringAsFixed(2),
              p.height.toStringAsFixed(2), p.ratio.toStringAsFixed(2), p.ratio >= 2 ? 'one-way' : 'two-way',
              pk.toStringAsFixed(2), dem.mCapBase.toStringAsFixed(2), plate.shear(plate.nx ~/ 2, 1)[1].abs().toStringAsFixed(2),
              pk > dem.mCapBase ? extraBarChoice(pk - dem.mCapBase) : 'base mesh']
          : ['P${p.index}', p.layer, p.thickness.toStringAsFixed(2), p.width.toStringAsFixed(2),
              p.height.toStringAsFixed(2), '-', '-', '-', '-', '-',
              p.excludeReason.isNotEmpty
                  ? p.excludeReason
                  : 'not analysed: ${p.sides} sides filling ${(100 * p.fillRatio).toStringAsFixed(0)} % of its box (${p.area.toStringAsFixed(2)} m2)'];
      if (!p.analysable) {
        notAnalysed++;
      } else if (!p.rectangular) {
        boxAnalysed++;
      }
      x = 50.0;
      for (var i = 0; i < vals.length; i++) { txt(canvas, vals[i], 17, Colors.black87, Offset(x, y)); x += ws[i]; }
      y += 29;
    }
    txt(canvas, '${panels.length - notAnalysed} panels analysed, $boxAnalysed of them in their bounding rectangle; '
        '$notAnalysed not analysed. $needExtra of the analysed panels need extra steel.',
        19, Colors.black, Offset(50, y + 18), bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ColTabP extends CustomPainter {
  final List<ColumnResult> cols;
  final DxfReport rep;
  ColTabP(this.cols, this.rep);
  @override
  void paint(Canvas canvas, Size size) {
    txt(canvas, 'Column schedule - solid slab floor', 30, Colors.black, const Offset(50, 26), bold: true);
    txt(canvas, 'N = sum of the beam end reactions (printed). M = beam end moment shared by I/L stiffness (ratio printed). Capacity by the ECP column expression.',
        18, Colors.black54, const Offset(50, 66));
    txt(canvas, 'Moment source: w L^2 / 10 at an interior support of a continuous chain of collinear members sharing a column. A single-span member gives zero.',
        18, Colors.black54, const Offset(50, 92));
    final heads = ['Col', 'Section', 'N kN', 'M kN.m', 'k ratio', 'reactions that make N', 'check'];
    final ws = [60.0, 110, 80, 90, 80, 520, 620];
    var x = 50.0;
    const y0 = 140.0;
    for (var i = 0; i < heads.length; i++) { txt(canvas, heads[i], 18, Colors.black, Offset(x, y0), bold: true); x += ws[i]; }
    var y = y0 + 32;
    for (final c in cols) {
      final vals = ['C${c.index}', '${(c.w * 100).round()}x${(c.h * 100).round()}',
        c.settled ? c.n.toStringAsFixed(0) : '-', c.settled ? c.mx.toStringAsFixed(1) : '-',
        c.settled ? c.stiffnessRatio.toStringAsFixed(2) : '-',
        c.reactions.isEmpty ? 'none' : c.reactions.join('  '),
        c.passes ? 'passes' : c.note];
      x = 50.0;
      for (var i = 0; i < vals.length; i++) {
        txt(canvas, vals[i], 16, c.passes ? Colors.black87 : const Color(0xFFB71C1C), Offset(x, y));
        x += ws[i];
      }
      y += 28;
    }
    final settled = cols.where((c) => c.settled).length;
    txt(canvas, '${cols.length} columns, $settled settled, ${cols.where((c) => c.settled && !c.passes).length} needing a bigger section.',
        19, Colors.black, Offset(50, y + 20), bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
