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
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'Amiri', fontSize: size, color: col,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      textDirection: TextDirection.ltr)..layout();
  tp.paint(c, at);
}

class GroupP extends CustomPainter {
  final List<ColumnGroupRow> rows;
  final int topFloor;
  GroupP(this.rows, this.topFloor);
  @override
  void paint(Canvas canvas, Size size) {
    txt(canvas, 'Column sections by floor group - flat slab floor, plan3.dxf', 26, Colors.black, const Offset(50, 26), bold: true);
    txt(canvas, 'Governing column C19, the most loaded at this floor (175 kN of tributary load). The other 28 columns carry less, so this table is not a table of all of them.',
        16, Colors.black54, const Offset(50, 64));
    txt(canvas, 'Floors above ground: $topFloor. His grouping: basement and ground one section, then one section every two floors.',
        16, Colors.black54, const Offset(50, 88));
    txt(canvas, 'AXIAL ONLY. No moment and no slenderness in this table, so the utilisation is not a pass and no section here is a design.',
        17, const Color(0xFFB71C1C), const Offset(50, 112), bold: true);
    final heads = ['Group', 'floors above', 'axial kN', 'his step', 'capacity kN', 'utilisation', 'spare kN'];
    final ws = [190.0, 130, 120, 130, 140, 130, 120];
    var x = 50.0;
    const y0 = 160.0;
    for (var i = 0; i < heads.length; i++) {
      txt(canvas, heads[i], 17, Colors.black, Offset(x, y0), bold: true);
      x += ws[i];
    }
    canvas.drawLine(Offset(50, y0 + 26), Offset(50 + ws.fold<double>(0, (a, b) => a + b), y0 + 26),
        Paint()..color = Colors.black45..strokeWidth = 1);
    var y = y0 + 40;
    for (final r in rows) {
      final vals = [
        r.label,
        '${r.floorsAbove}',
        r.n.toStringAsFixed(0),
        '${(r.b * 100).round()}x${(r.h * 100).round()}${r.atFloor ? " (at the floor)" : ""}',
        r.nCap.toStringAsFixed(0),
        '${(r.utilisation * 100).toStringAsFixed(0)} %',
        r.spare.toStringAsFixed(0),
      ];
      x = 50.0;
      for (var i = 0; i < vals.length; i++) {
        txt(canvas, vals[i], 17, Colors.black87, Offset(x, y));
        x += ws[i];
      }
      y += 36;
    }
    y += 24;
    void line(String s, {double sz = 15, Color col = Colors.black54, bool bold = false, double gap = 6}) {
      txt(canvas, s, sz, col, const Offset(50, 0).translate(0, y), bold: bold);
      y += sz + gap;
    }
    line('axial = C19\'s own tributary load at this floor x (floors above the group + 1); the +1 is the slab at the group\'s own level.',
        sz: 15);
    line('his step: the long side reduces 10 cm per group, as he drew it - 130x30 down to 80x30. It does not reach the practical floor on this column.',
        sz: 15);
    line('capacity: 0.35 fcu (Ac - As) + 0.67 fy As, As = 1 % of the section, fcu 25, fy 350, nu is not used in an axial check.',
        sz: 15);
    line('The moment and the required section are not in these rows yet. When they land they are added to these same rows, not to a rebuilt table.',
        sz: 15, col: Colors.black87, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('group sheet', (tester) async {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final rows = columnGroupTable(inp, punch, topFloor: 10);
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    const cw = 1080.0, ch = 640.0;
    final key = GlobalKey();
    tester.view.physicalSize = Size(cw, ch);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
            child: CustomPaint(painter: GroupP(rows, 10)))))));
    await tester.pumpAndSettle();
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    late Uint8List bytes;
    await tester.runAsync(() async {
      final img = await b.toImage(pixelRatio: 1.0);
      bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    File('/downloads/group-table.png').writeAsBytesSync(bytes);
    print('/downloads/group-table.png ${bytes.length}');
  });
}
