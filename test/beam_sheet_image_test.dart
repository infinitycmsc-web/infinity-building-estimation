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
          style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: size,
              color: col,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      textDirection: TextDirection.ltr)
    ..layout();
  tp.paint(c, at);
}

class BeamTabP extends CustomPainter {
  final List<FrameBeam> beams;
  final List<BeamCaseRow> out;
  final List<ColumnResult> cols;
  BeamTabP(this.beams, this.out, this.cols);
  @override
  void paint(Canvas canvas, Size size) {
    txt(canvas, 'Beam schedule - solid slab floor', 30, Colors.black, const Offset(50, 24), bold: true);
    txt(canvas, 'w = 10.90 kN/m2 x tributary width, the same line load the column sheet uses. '
        'M+ = 1/8 wL2 simple, 1/14 wL2 end span, 1/16 wL2 interior span.',
        17, Colors.black54, const Offset(50, 62));
    txt(canvas, 'M- = wL2/10 where the member is in a continuous chain with a column at both ends: the same rule and the same test '
        'as the column sheet, so the two agree. A simply supported member prints 0.0, not a dash.',
        17, Colors.black54, const Offset(50, 86));
    txt(canvas, 'Every beam carries top steel: the greater of the moment requirement, a tenth of the bottom steel, or two bars. '
        'A dash only ever means the member is not settled.',
        17, Colors.black54, const Offset(50, 158));
    txt(canvas, 'Steel: ECP singly reinforced, b = 250 mm, fcu 25, fy 350, cover 40. As,min = 0.25 % b h. '
        'Links 8 mm two legs, vc = 0.16 sqrt(fcu/1.5), vmax = 0.70 sqrt(fcu/1.5), spacing max 200 mm.',
        17, Colors.black54, const Offset(50, 110));
    txt(canvas, 'Depth h = span/12 rounded up to 50 mm, minimum 400 mm, raised only when the steel does not fit.',
        17, Colors.black54, const Offset(50, 134));
    final heads = ['Beam', 'case', 'L m', 'b x h mm', 'tw m', 'w kN/m', 'M+ kN.m', 'M- kN.m',
        'As+ mm2', 'bottom', 'As- mm2', 'top', 'V kN', 'links'];
    final ws = <double>[70, 130, 60, 100, 60, 80, 80, 80, 80, 80, 80, 70, 70, 110];
    var x = 50.0;
    const y0 = 194.0;
    for (var i = 0; i < heads.length; i++) {
      txt(canvas, heads[i], 17, Colors.black, Offset(x, y0), bold: true);
      x += ws[i];
    }
    canvas.drawLine(Offset(50, y0 + 26), Offset(50 + ws.fold<double>(0, (a, b) => a + b), y0 + 26),
        Paint()..color = Colors.black54..strokeWidth = 1);
    var y = y0 + 36;
    for (final b in beams) {
      final vals = [
        'B${b.index}',
        b.caseName.replaceAll('_', ' '),
        b.span.toStringAsFixed(2),
        '${(b.width * 1000).round()}x${(b.h * 1000).round()}',
        b.tributary.toStringAsFixed(2),
        b.wLine.toStringAsFixed(1),
        b.mPos.toStringAsFixed(1),
        b.mNeg.toStringAsFixed(1),
        b.asBottom.toStringAsFixed(0),
        b.barsBottom,
        b.asTop.toStringAsFixed(0),
        b.barsTop,
        b.shear.toStringAsFixed(1),
        'T${b.linkDia}@${b.linkSpacing.round()}',
      ];
      x = 50.0;
      for (var i = 0; i < vals.length; i++) {
        txt(canvas, vals[i], 16, b.ok ? Colors.black87 : const Color(0xFFB71C1C), Offset(x, y));
        x += ws[i];
      }
      y += 27;
    }
    final mNegCount = beams.where((b) => b.mNeg > 0).length;
    txt(canvas, '${beams.length} beams designed, ${beams.where((b) => !b.ok).length} failing, '
        '$mNegCount with a support moment. ${cols.where((c) => c.settled).length} columns on the column sheet.',
        19, Colors.black, Offset(50, y + 16), bold: true);
    y += 52;
    canvas.drawLine(Offset(50, y), Offset(1450, y), Paint()..color = Colors.black26..strokeWidth = 1);
    y += 14;
    txt(canvas, 'Not designed, and why', 21, Colors.black, Offset(50, y), bold: true);
    y += 30;
    txt(canvas, 'In the flat slab part of the floor no beams are drawn and both beams and columns stop at that boundary. '
        'The engineer has confirmed this is normal.', 17, const Color(0xFF1B5E20), Offset(50, y));
    y += 26;
    for (final r in out) {
      txt(canvas, 'B${r.index}  ${r.reason}', 16, Colors.black87, Offset(50, y));
      y += 24;
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('beam schedule image', (tester) async {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    final cols = designColumnsFromFrames(rep, rows, chains: chains);
    final beams = designBeamsFromCases(rep, rows, chains: chains);
    final out = rows.where((r) => !r.settled).toList();
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    const cw = 1480.0;
    final ch = 340.0 + beams.length * 27 + 90 + out.length * 24 + 60;
    final key = GlobalKey();
    tester.view.physicalSize = Size(cw, ch);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
                key: key,
                child: Container(
                    width: cw,
                    height: ch,
                    color: Colors.white,
                    child: CustomPaint(painter: BeamTabP(beams, out, cols)))))));
    await tester.pumpAndSettle();
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    late Uint8List bytes;
    await tester.runAsync(() async {
      final img = await b.toImage(pixelRatio: 1.0);
      bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    File('/downloads/beam-schedule.png').writeAsBytesSync(bytes);
    print('/downloads/beam-schedule.png ${bytes.length} $cw x $ch');
  });
}
