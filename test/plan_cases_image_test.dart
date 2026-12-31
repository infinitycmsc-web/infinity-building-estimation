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

  testWidgets('plan cases image', (tester) async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final model = buildBeamMembers(rep);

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

    const px = 130.0; // pixels per metre
    final canvasW = (w * px) + 520 + 150; // legend strip left, label room right
    final canvasH = (h * px) + 120;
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
            width: canvasW,
            height: canvasH,
            color: Colors.white,
            child: Stack(children: [
              Positioned(
                left: 0, top: 0, right: 0, bottom: 0,
                child: CustomPaint(
                  painter: PlanCasesPainter(rep, rows, minX, minY, w, h, px, 520.0, 60.0, model),
                ),
              ),
              Positioned(left: 20, top: 20, child: SizedBox(width: 480, child: LegendBlock(rows: rows, model: model))),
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
    File('/tmp/plan-cases.png').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('PNG ${bytes.length} size ${canvasW.round()}x${canvasH.round()} members ${rows.length}');
  });
}

class LegendBlock extends StatelessWidget {
  final List<BeamCaseRow> rows;
  final BeamModel model;
  const LegendBlock({super.key, required this.rows, required this.model});
  @override
  Widget build(BuildContext context) {
    String cat(BeamCaseRow r) {
      if (!r.settled) return 'open';
      if (r.supportKinds.contains('beam')) return 'onbeam';
      return r.caseName;
    }

    int n(String c) => rows.where((r) => cat(r) == c).length;
    Widget line(Color col, String ar, String en, int count) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Container(width: 34, height: 12, color: col),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ar,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(fontFamily: 'Amiri', fontSize: 34, color: Colors.black)),
                Text('$en  $count',
                    style: const TextStyle(fontFamily: 'Amiri', fontSize: 22, color: Colors.black54)),
              ]),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('تصنيف الكمرات على المخطط',
          textDirection: TextDirection.rtl,
          style: TextStyle(fontFamily: 'Amiri', fontSize: 40, fontWeight: FontWeight.bold)),
      const SizedBox(height: 18),
      line(const Color(0xFF1B5E20), 'بسيطة: كمرة بين عمودين', 'simple, column to column', n('simple')),
      line(const Color(0xFF0D47A1), 'بسيطة بكابولي', 'simple with cantilever', n('simple_cantilever')),
      line(const Color(0xFF4A148C), 'مستمرة', 'continuous', n('continuous')),
      line(const Color(0xFFEF6C00), 'مرتكزة على كمرة', 'bearing on a beam - case pending', n('onbeam')),
      line(const Color(0xFFB71C1C), 'غير محسومة', 'open - not assigned', n('open')),
      const SizedBox(height: 8),
      const Text('عدد الكمرات', textDirection: TextDirection.rtl,
          style: TextStyle(fontFamily: 'Amiri', fontSize: 30)),
      Text('${rows.length}', style: const TextStyle(fontFamily: 'Amiri', fontSize: 46)),
      const SizedBox(height: 10),
      Text('lines read ${model.lines}, stray lines dropped ${model.strayLines.length}, '
          'runs ${model.runs}, joined across a gap ${model.bridged}',
          style: const TextStyle(fontFamily: 'Amiri', fontSize: 19, color: Colors.black54)),
      Text('if single lines: ${model.runs} members; if edge pairs: ${model.members.length}',
          style: const TextStyle(fontFamily: 'Amiri', fontSize: 19, color: Colors.black54)),
      Text('edge pairs ${model.pairs}, single lines ${model.singles}',
          style: const TextStyle(fontFamily: 'Amiri', fontSize: 19, color: Colors.black54)),
    ]);
  }
}

class PlanCasesPainter extends CustomPainter {
  final DxfReport rep;
  final List<BeamCaseRow> rows;
  final double minX, minY, w, h, px, leftPad, topPad;
  final BeamModel model;
  PlanCasesPainter(this.rep, this.rows, this.minX, this.minY, this.w, this.h, this.px, this.leftPad, this.topPad, this.model);

  Offset pt(double x, double y) => Offset(leftPad + (x - minX) * px, topPad + (h - (y - minY)) * px);

  String cat(BeamCaseRow r) {
    if (!r.settled) return 'open';
    if (r.supportKinds.contains('beam')) return 'onbeam';
    return r.caseName;
  }

  Color colourFor(String c) => switch (c) {
        'simple' => const Color(0xFF1B5E20),
        'simple_cantilever' => const Color(0xFF0D47A1),
        'continuous' => const Color(0xFF4A148C),
        'onbeam' => const Color(0xFFEF6C00),
        _ => const Color(0xFFB71C1C),
      };

  @override
  void paint(Canvas canvas, Size size) {
    final grey = Paint()
      ..color = const Color(0xFFBDBDBD)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    for (final b in rep.beams) {
      canvas.drawLine(pt(b.x1, b.y1), pt(b.x2, b.y2), grey);
    }
    final colFill = Paint()..color = const Color(0xFF757575);
    for (final c in rep.columns) {
      final a = pt(c.minX, c.maxY), b2 = pt(c.maxX, c.minY);
      canvas.drawRect(Rect.fromPoints(a, b2), colFill);
    }
    // members on top
    final labels = <MapEntry<BeamCaseRow, Rect>>[];
    for (final r in rows) {
      final m = r.member;
      final p = Paint()
        ..color = colourFor(cat(r))
        ..strokeWidth = r.settled ? 7.0 : 9.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(pt(m.x1, m.y1), pt(m.x2, m.y2), p);
    }
    // labels: off the line, boxed, clear of the columns and the junctions, and
    // pushed apart so none overlaps another
    final avoid = <Rect>[];
    for (final c in rep.columns) {
      avoid.add(Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY)).inflate(10));
    }
    for (final r in rows) {
      for (final o in [pt(r.member.x1, r.member.y1), pt(r.member.x2, r.member.y2)]) {
        avoid.add(Rect.fromCenter(center: o, width: 30, height: 30));
      }
    }
    final placed = <Rect>[];
    var onColumn = 0;
    for (final r in rows) {
      final m = r.member;
      final mid = pt((m.x1 + m.x2) / 2, (m.y1 + m.y2) / 2);
      final ang = math.atan2(m.y2 - m.y1, m.x2 - m.x1);
      final nx = -math.sin(ang), ny = math.cos(ang);
      final tp = TextPainter(
        text: TextSpan(
          text: 'M${r.index}',
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 30,
            fontWeight: FontWeight.bold,
            color: colourFor(cat(r)),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      Rect? chosen;
      for (final rad in [26.0, 46.0, 68.0, 94.0]) {
        for (var k = 0; k < 8; k++) {
          final a = math.atan2(ny, nx) + k * math.pi / 4;
          final c = mid + Offset(math.cos(a) * rad, math.sin(a) * rad);
          final rect = Rect.fromCenter(
              center: c, width: tp.width + 10, height: tp.height + 6);
          if (rect.left < leftPad - 8 || rect.right > size.width - 8) continue;
          if (rect.top < 8 || rect.bottom > size.height - 8) continue;
          if (placed.any((q) => q.overlaps(rect))) continue;
          if (avoid.any((q) => q.overlaps(rect))) continue;
          chosen = rect;
          break;
        }
        if (chosen != null) break;
      }
      if (chosen == null) {
        chosen = Rect.fromCenter(
            center: mid, width: tp.width + 10, height: tp.height + 6);
      }
      if (avoid.any((q) => q.overlaps(chosen!))) onColumn++;
      placed.add(chosen);
      canvas.drawRRect(
        RRect.fromRectAndRadius(chosen, const Radius.circular(5)),
        Paint()..color = Colors.white.withValues(alpha: 0.92),
      );
      tp.paint(canvas, Offset(chosen.left + 5, chosen.top + 2));
      labels.add(MapEntry(r, chosen));
    }
    // ignore: avoid_print
    print('labels on a column or a junction $onColumn of ${labels.length}');
    // report any overlap that survived, so it is checked by numbers not by eye
    var clashes = 0;
    for (var a = 0; a < labels.length; a++) {
      for (var b = a + 1; b < labels.length; b++) {
        if (labels[a].value.overlaps(labels[b].value)) {
          clashes++;
          // ignore: avoid_print
          print('LABEL CLASH M${labels[a].key.index} M${labels[b].key.index}');
        }
      }
    }
    // ignore: avoid_print
    print('label clashes $clashes of ${labels.length}');
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
