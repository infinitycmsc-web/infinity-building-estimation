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
  testWidgets('slab analysis sheet', (tester) async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final model = buildBeamMembers(rep);
    final panels = findSlabPanels(model.members, rep: rep);
    final an = [for (final p in panels) analyseSlab(p)];
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final loader = FontLoader('Amiri')..addFont(Future.value(fontData));
    await loader.load();

    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final c in rep.columns) {
      minX = math.min(minX, c.minX); maxX = math.max(maxX, c.maxX);
      minY = math.min(minY, c.minY); maxY = math.max(maxY, c.maxY);
    }
    for (final b in rep.beams) {
      minX = math.min(minX, math.min(b.x1, b.x2)); maxX = math.max(maxX, math.max(b.x1, b.x2));
      minY = math.min(minY, math.min(b.y1, b.y2)); maxY = math.max(maxY, math.max(b.y1, b.y2));
    }
    final w = maxX - minX, h = maxY - minY;
    const px = 100.0;
    const leftPad = 60.0, topPad = 90.0, tableW = 900.0;
    final canvasW = w * px + leftPad * 2 + tableW;
    final canvasH = h * px + topPad + 80;
    final key = GlobalKey();
    tester.view.physicalSize = Size(canvasW, canvasH);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Container(
            width: canvasW, height: canvasH, color: Colors.white,
            child: Stack(children: [
              Positioned(left: 0, top: 0, right: 0, bottom: 0,
                child: CustomPaint(painter: SlabPainter(rep, an, minX, minY, h, px, leftPad, topPad, tableW))),
            ]),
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
    File('/tmp/slab-analysis.png').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('PNG ${bytes.length} ${canvasW.round()}x${canvasH.round()} panels ${panels.length}');
  });
}

class SlabPainter extends CustomPainter {
  final DxfReport rep;
  final List<SlabAnalysis> an;
  final double minX, minY, h, px, leftPad, topPad, tableW;
  SlabPainter(this.rep, this.an, this.minX, this.minY, this.h, this.px, this.leftPad, this.topPad, this.tableW);
  Offset pt(double x, double y) => Offset(leftPad + (x - minX) * px, topPad + (h - (y - minY)) * px);

  TextPainter txt(String s, double size, Color c, {bool rtl = false, bool bold = false}) {
    return TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: c,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    )..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grey = Paint()..color = const Color(0xFFCFCFCF)..strokeWidth = 1.2..style = PaintingStyle.stroke;
    for (final b in rep.beams) { canvas.drawLine(pt(b.x1, b.y1), pt(b.x2, b.y2), grey); }
    for (final a in an) {
      final p = a.panel;
      final path = Path();
      for (var i = 0; i < p.xs.length; i++) {
        final o = pt(p.xs[i], p.ys[i]);
        if (i == 0) path.moveTo(o.dx, o.dy); else path.lineTo(o.dx, o.dy);
      }
      path.close();
      final settled = a.settled;
      canvas.drawPath(path, Paint()..color = (settled ? const Color(0xFF1B5E20) : const Color(0xFFB71C1C)).withValues(alpha: 0.16));
      canvas.drawPath(path, Paint()..color = settled ? const Color(0xFF1B5E20) : const Color(0xFFB71C1C)..strokeWidth = 2..style = PaintingStyle.stroke);
      final c = pt((p.minX + p.maxX) / 2, (p.minY + p.maxY) / 2);
      final t1 = txt('S${p.index}', 30, Colors.black, bold: true);
      t1.paint(canvas, c - Offset(t1.width / 2, t1.height / 2 + 26));
      final t2 = settled
          ? txt('M+ ${a.mxPos.toStringAsFixed(1)}  M- ${a.mxNeg.toStringAsFixed(1)}', 22, const Color(0xFF1B5E20))
          : txt('not settled', 22, const Color(0xFFB71C1C));
      t2.paint(canvas, c - Offset(t2.width / 2, t2.height / 2 - 8));
    }
    final colFill = Paint()..color = const Color(0xFF616161);
    for (final c in rep.columns) {
      canvas.drawRect(Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY)), colFill);
    }
    // title
    final tx = leftPad + (size.width - leftPad * 2 - tableW) + 40;
    txt('تحليل البلاطات: الأحمال والعزوم والقص', 38, Colors.black, rtl: true, bold: true)
        .paint(canvas, Offset(tx, 12));
    txt('slab analysis - loads, moments and shear per panel, from the beams his plan encloses',
        19, Colors.black54).paint(canvas, Offset(tx, 58));
    var ty = topPad + 6;
    final heads = ['S', 'Lx', 'Ly', 'r', 'area', 'fill', 'wu', 'Mx+', 'Mx-', 'My+', 'My-', 'Vx', 'Vy', 'state'];
    final widths = [34.0, 48, 48, 44, 56, 48, 54, 54, 54, 54, 54, 50, 50, 120];
    var x = tx;
    for (var i = 0; i < heads.length; i++) {
      txt(heads[i], 19, Colors.black, bold: true).paint(canvas, Offset(x, ty));
      x += widths[i];
    }
    ty += 30;
    for (final a in an) {
      final p = a.panel;
      final dash = '-';
      final vals = [
        'S${p.index}', p.width.toStringAsFixed(2), p.height.toStringAsFixed(2), p.ratio.toStringAsFixed(2),
        p.area.toStringAsFixed(1), (p.area / (p.width * p.height)).toStringAsFixed(2),
        a.settled ? a.wu.toStringAsFixed(2) : dash,
        a.settled ? a.mxPos.toStringAsFixed(1) : dash,
        a.settled ? a.mxNeg.toStringAsFixed(1) : dash,
        a.settled ? a.myPos.toStringAsFixed(1) : dash,
        a.settled ? a.myNeg.toStringAsFixed(1) : dash,
        a.settled ? a.vx.toStringAsFixed(1) : dash,
        a.settled ? a.vy.toStringAsFixed(1) : dash,
        a.settled ? 'settled' : 'not settled',
      ];
      x = tx;
      for (var i = 0; i < vals.length; i++) {
        txt(vals[i], 18, a.settled ? Colors.black87 : const Color(0xFFB71C1C)).paint(canvas, Offset(x, ty));
        x += widths[i];
      }
      ty += 26;
    }
    ty += 16;
    final a0 = an.isEmpty ? null : an.first;
    if (a0 != null) {
      final lines = [
        'INPUTS (every one of them printed so they can be corrected):',
        'slab thickness t = ${a0.t.toStringAsFixed(2)} m    concrete 25 kN/m3  ->  own weight ${a0.gOwn.toStringAsFixed(2)} kN/m2',
        'finishes ${a0.gFin.toStringAsFixed(2)} kN/m2    partitions ${a0.gPart.toStringAsFixed(2)} kN/m2    live ${a0.qLive.toStringAsFixed(2)} kN/m2',
        'dead total ${a0.gTotal.toStringAsFixed(2)} kN/m2    factored wu = 1.4 G + 1.6 Q = ${a0.wu.toStringAsFixed(2)} kN/m2',
        'two-way split: wx = wu Lx^4/(Lx^4+Ly^4) to the short direction, wy = wu - wx',
        'M+ = w L^2 / 8 per strip    M- = one third of M+ (continuity allowance, to be replaced by his table)',
        'V = w L / 2 per strip at the support',
      ];
      for (final l in lines) {
        txt(l, 18, Colors.black87).paint(canvas, Offset(tx, ty));
        ty += 24;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
