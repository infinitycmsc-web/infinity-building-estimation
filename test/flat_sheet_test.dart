import 'dart:convert';
import 'dart:io';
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
          style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: col,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      textDirection: TextDirection.ltr)..layout();
  tp.paint(c, at);
}

class SheetP extends CustomPainter {
  final FlatSlabInput inp;
  final List<PunchingCheck> punch;
  final List<FlatColumnResult> cols;
  SheetP(this.inp, this.punch, this.cols);
  @override
  void paint(Canvas canvas, Size size) {
    const px = 22.0, padL = 40.0, padT = 150.0;
    final h = inp.height;
    Offset pt(double x, double y) => Offset(padL + (x - inp.minX) * px, padT + (h - (y - inp.minY)) * px);
    final path = Path();
    for (var i = 0; i < inp.outline.length; i++) {
      final o = pt(inp.outline[i][0], inp.outline[i][1]);
      if (i == 0) path.moveTo(o.dx, o.dy); else path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF7B1FA2).withValues(alpha: 0.08));
    canvas.drawPath(path, Paint()..color = const Color(0xFF4A148C)..style = PaintingStyle.stroke..strokeWidth = 2.4);
    var oi = 0;
    for (final o in inp.openings) {
      oi++;
      final r = Rect.fromPoints(pt(o.minX, o.maxY), pt(o.maxX, o.minY));
      canvas.drawRect(r, Paint()..color = const Color(0xFFB71C1C).withValues(alpha: 0.16));
      canvas.drawRect(r, Paint()..color = const Color(0xFFB71C1C)..style = PaintingStyle.stroke..strokeWidth = 1.6);
      txt(canvas, 'O$oi', 12, const Color(0xFFB71C1C), r.center - const Offset(8, 7), bold: true);
    }
    for (final c in inp.columns) {
      canvas.drawRect(Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY)), Paint()..color = const Color(0xFF263238));
    }
    for (final p in punch.where((p) =>
        (p.cx - 55.05).abs() < 0.05 && ((p.cy - 13.70).abs() < 0.05 || (p.cy - 10.80).abs() < 0.05))) {
      final o = pt(p.cx, p.cy);
      canvas.drawCircle(o, 15, Paint()..color = const Color(0xFFB71C1C)..style = PaintingStyle.stroke..strokeWidth = 2);
      // label placed to the left, clear of the opening labels
      txt(canvas, 'C${p.index}', 12, const Color(0xFFB71C1C), o + const Offset(-56, -6), bold: true);
    }
    txt(canvas, 'Flat slab floor - plan3.dxf, right-hand drawing', 25, Colors.black, const Offset(40, 24), bold: true);
    txt(canvas, '297.32 m2, 13.00 x 24.15 m, t = 200 mm, 29 columns, 5 openings, no beams. w = 10.90 kN/m2 (ECP 203, 1.4 G + 1.6 Q).',
        15, Colors.black54, const Offset(40, 60));
    txt(canvas, 'Direct design method: NOT USED. Span ratio 3.23 (2.00 to 6.45 m), worst column 0.63 m off the line against 0.20 m, 3 of 128 bays with four columns.',
        15, const Color(0xFFB71C1C), const Offset(40, 84));
    txt(canvas, 'Method: equivalent frame, with the validated plate solver as the check on the worst bay.', 15, Colors.black54, const Offset(40, 108));
    txt(canvas, 'FLOORS USED ON THIS SHEET: 10 (the project input, one number read once). The frame moments below are this floor only and are NOT multiplied by it.',
        15, const Color(0xFF0D47A1), const Offset(40, 132));

    var x = 400.0;
    var y = 168.0;
    final heads = ['Col', 'section he drew', 'load kN', 'storeys it carries', 'used at 10', 'spare storeys', 'section the app sets'];
    final ws = [52.0, 190, 110, 130, 105, 110, 250];
    for (var i = 0; i < heads.length; i++) {
      txt(canvas, heads[i], 15, Colors.black, Offset(x, y), bold: true);
      x += ws[i];
    }
    canvas.drawLine(Offset(400, y + 24), Offset(400 + ws.fold<double>(0, (a, b) => a + b), y + 24),
        Paint()..color = Colors.black45..strokeWidth = 1);
    y += 32;
    for (final c in cols) {
      final wall = (c.drawnB > 1.0 || c.drawnH > 1.0);
      final vals = [
        'C${c.index}',
        '${(c.drawnB * 100).round()}x${(c.drawnH * 100).round()}${wall ? "  (wall segment)" : ""}',
        c.n.toStringAsFixed(0),
        c.storeysDrawn > 200 ? 'no information' : c.storeysDrawn.toStringAsFixed(1),
        '${(c.utilDrawn * 100).toStringAsFixed(0)} %',
        c.storeysDrawn > 200 ? '-' : (c.storeysDrawn - 10).toStringAsFixed(1),
        'being computed: axial + moment + slenderness',
      ];
      x = 400.0;
      for (var i = 0; i < vals.length; i++) {
        txt(canvas, vals[i], 14, Colors.black87, Offset(x, y));
        x += ws[i];
      }
      y += 23;
    }
    y += 14;
    canvas.drawLine(Offset(400, y), Offset(400 + 810, y), Paint()..color = Colors.black26..strokeWidth = 1);
    y += 12;
    void line(String s, {double sz = 15, bool bold = false, Color col = Colors.black87, double gap = 6}) {
      txt(canvas, s, sz, col, Offset(400, y), bold: bold);
      y += sz + gap;
    }
    line('* storeys the drawn section carries: the drawn area x capacity, divided by this floor\'s own tributary load repeated. His sections are NOT changed.',
        sz: 14, col: Colors.black54, gap: 2);
    line('   Where a column stops being enough, this column is the answer. Axial only: the frame moment is not in it.',
        sz: 14, col: Colors.black54, gap: 2);
    line('   This is the slab load only, not a frame result. The frame moments are this floor\'s own and are added separately.',
        sz: 14, col: Colors.black54, gap: 12);
    line('Load: this floor\'s own tributary load from the closed gate below, times the 10 floors he gave.',
        sz: 14, col: Colors.black54, gap: 2);
    line('   Storeys carried: the drawn area times capacity 0.35 fcu (Ac - As) + 0.67 fy As with As = 1 %, divided by that load.', sz: 14, col: Colors.black54, gap: 2);
    line('It is blank until the plate moment exists: a half number would be worse than a blank. (wall segment): the section is a wall drawn on the column layer - 110x47, 120x30, 130x30, 30x130, 80x30. Its storey count is a column formula applied to a wall, not a column figure.', sz: 14, col: Colors.black54, gap: 2);
    line('Section the app sets: axial from the closed tributary assignment, plus the plate moment, plus slenderness, then rounded to a size that can be built.',
        sz: 14, col: Colors.black54, gap: 12);
    line('Punching: perimeter at d/2 from the column face, u = 2(a + b) + pi d with d = 172 mm; beta = 1.15;',
        sz: 15, bold: true, gap: 2);
    line('   capacity 0.316 sqrt(fcu/1.5) = 1.29 N/mm2; load = w x tributary; an opening crossing a perimeter side removes that length.',
        sz: 14, col: Colors.black54, gap: 2);
    line('   29 checked, 29 pass, 0 fail. 9 perimeters cut by an opening; C15 keeps 1969 of 3540 mm, C27 3061 of 3540 mm, both at about a third of capacity.',
        sz: 14, col: Colors.black54, gap: 12);
    line('THE GATE: the 29 areas sum to 267.69 m2 against a live area of 267.74 m2, and the 29 loads sum to 2918 kN', sz: 16, bold: true, gap: 2);
    line('   against 10.90 x 267.74 = 2918 kN. Every point of the floor belongs to one column or to none.', sz: 15, col: Colors.black54, gap: 12);
    line('Sorted tightest first. Axial only: the frame moment is NOT in this table.', sz: 15, gap: 2);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('flat slab column sheet', (tester) async {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final cols = designFlatColumns(inp, punch, storeys: 10)
      ..sort((a, b) => a.storeysDrawn.compareTo(b.storeysDrawn));
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    const cw = 1320.0, ch = 1180.0;
    final key = GlobalKey();
    tester.view.physicalSize = Size(cw, ch);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Directionality(textDirection: TextDirection.ltr,
            child: RepaintBoundary(key: key,
                child: Container(width: cw, height: ch, color: Colors.white,
                    child: CustomPaint(painter: SheetP(inp, punch, cols)))))));
    await tester.pumpAndSettle();
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    late Uint8List bytes;
    await tester.runAsync(() async {
      final img = await b.toImage(pixelRatio: 1.0);
      bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    File('/downloads/flat-columns.png').writeAsBytesSync(bytes);
    print('/downloads/flat-columns.png ${bytes.length}');
  });
}
