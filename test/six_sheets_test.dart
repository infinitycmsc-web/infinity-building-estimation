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

class ScheduleP extends CustomPainter {
  final String group;
  final int columns;
  final List<SectionScheduleRow> rows;
  ScheduleP(this.group, this.columns, this.rows);
  @override
  void paint(Canvas canvas, Size size) {
    txt(canvas, 'Column schedule - group $group', 26, Colors.black, const Offset(50, 26), bold: true);
    txt(canvas, 'Flat slab floor, plan3.dxf. Ten floors above ground. $columns columns in this group.',
        16, Colors.black54, const Offset(50, 62));
    txt(canvas, 'AXIAL ONLY. No moment and no slenderness, so no row here is a design and a low utilisation is not a pass.',
        17, const Color(0xFFB71C1C), const Offset(50, 88), bold: true);
    final heads = ['section', 'count', 'governing load kN', 'utilisation', 'note', 'columns'];
    final ws = [120.0, 90, 190, 130, 200, 320];
    var x = 50.0;
    const y0 = 136.0;
    for (var i = 0; i < heads.length; i++) {
      txt(canvas, heads[i], 17, Colors.black, Offset(x, y0), bold: true);
      x += ws[i];
    }
    canvas.drawLine(Offset(50, y0 + 26), Offset(50 + ws.fold<double>(0, (a, b) => a + b), y0 + 26),
        Paint()..color = Colors.black45..strokeWidth = 1);
    var y = y0 + 40;
    for (final r in rows) {
      final notes = <String>[
        if (r.flagged) 'FLAGGED: over capacity',
        if (r.atFloor) 'at the practical floor',
        if (r.notASimpleSection) '${r.kind} shape, not a simple section',
      ];
      final note = notes.isEmpty ? '-' : notes.join('; ');
      final vals = [
        r.section,
        '${r.count}',
        r.maxN.toStringAsFixed(0),
        '${(r.maxUtil * 100).toStringAsFixed(0)} %',
        note,
        r.flagged ? r.columns.map((c) => 'C$c').join(', ') : '',
      ];
      x = 50.0;
      for (var i = 0; i < vals.length; i++) {
        txt(canvas, vals[i], 16, r.flagged ? const Color(0xFFB71C1C) : Colors.black87, Offset(x, y));
        x += ws[i];
      }
      y += 30;
    }
    y += 20;
    void line(String s, {double sz = 15, Color col = Colors.black54, bool bold = false, double gap = 6}) {
      txt(canvas, s, sz, col, Offset(50, y), bold: bold);
      y += sz + gap;
    }
    final flaggedRows = rows.where((r) => r.flagged).length;
    line(flaggedRows == 0
            ? 'No row is flagged: on axial alone nothing on his drawing is short, and the moment is what will decide it.'
            : '$flaggedRows of ${rows.length} rows are flagged over capacity.',
        sz: 15, col: Colors.black87, bold: true);
    line('Sections step 10 cm per group on each column\'s own long side. A section marked at the practical floor cannot step again.',
        sz: 15);
    line('Load: the column\'s own tributary load at this floor x (floors above the group + 1). Capacity 0.35 fcu (Ac - As) + 0.67 fy As, As = 1 %, fcu 25, fy 350.',
        sz: 15);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('six group sheets', (tester) async {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final tables = columnGroupTables(inp, punch, topFloor: 10);
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    for (var i = 0; i < tables.length; i++) {
      final rows = scheduleBySection(tables[i]);
      final group = tables[i].first.label.replaceAll('+', '-');
      const cw = 1080.0;
      final ch = 300.0 + rows.length * 30 + 150;
      final key = GlobalKey();
      tester.view.physicalSize = Size(cw, ch);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.ltr,
          child: RepaintBoundary(key: key, child: Container(width: cw, height: ch, color: Colors.white,
              child: CustomPaint(painter: ScheduleP(group, tables[i].length, rows)))))));
      await tester.pumpAndSettle();
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      late Uint8List bytes;
      await tester.runAsync(() async {
        final img = await b.toImage(pixelRatio: 1.0);
        bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      });
      final path = '/downloads/col-group-${i + 1}-$group.png';
      File(path).writeAsBytesSync(bytes);
      print('$path ${bytes.length}');
    }
  });
}
