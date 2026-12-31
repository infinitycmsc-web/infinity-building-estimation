import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('what each drawn width can actually hold', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    final fit = beamBarFit(rep, rows, frame);
    print('clear width: 120 mm beam -> ${beamClearWidth(0.12)} mm; 250 mm beam -> ${beamClearWidth(0.25)} mm  (cover 40, links 8)');
    for (final w in [0.12, 0.20, 0.25, 0.30]) {
      print('width ${(w * 1000).round()}: bars per layer ' +
          [12, 16, 18, 20, 25, 32].map((d) => 'T$d:${barsInOneLayer(w, d)}').join(' ') +
          '  max dia for two bars T${maxBarDiaForWidth(w)}');
    }
    var designedOk = 0, designedBad = 0, fitsOk = 0, fitsBad = 0;
    for (final f in fit) {
      if (f.designedFits) { designedOk++; } else { designedBad++; }
      if (f.fitsInWidth) { fitsOk++; } else { fitsBad++; }
      if (!f.designedFits || !f.fitsInWidth) {
        print('${f.mark} ${(f.width * 1000).round()}x${(f.h * 1000).round()} '
            'As bot ${f.asBottom.toStringAsFixed(0)} top ${f.asTop.toStringAsFixed(0)}  '
            'sheet ${f.designedBottom}/${f.designedTop}  '
            'room for ${f.fitBottom} bars of the sheet diameter, max dia T${f.maxDia}  '
            '-> fits: ${f.bottomInWidth}/${f.topInWidth}');
      }
    }
    print('members ${fit.length}: sheet arrangement fits its own width in $designedOk, does not in $designedBad');
    print('a single layer can carry the steel in $fitsOk, cannot in $fitsBad');

    // the design with the layer capacity as the constraint
    final redrawn = designBeamsFromCases(rep, rows,
        widthOf: (m) => beamDrawnWidth(rep, m, 0.25).width, fitBars: true);
    double barKg(String bars, double lengthM) {
      final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
      if (m == null) return 0;
      final n = int.parse(m.group(1)!), dia = int.parse(m.group(2)!);
      return n * (3.141592653589793 / 4 * dia * dia) * lengthM * 7850 / 1e6;
    }
    double kgOf(FrameBeam f) {
      final links = (f.span / (f.linkSpacing / 1000)).floor() + 1;
      final linkLen = 2 * ((f.width - 0.08) + (f.h - 0.08)) + 0.2;
      return barKg(f.barsBottom, f.span) + barKg(f.barsTop, f.span) +
          links * (3.141592653589793 / 4 * f.linkDia * f.linkDia) * linkLen * 7850 / 1e6;
    }
    var to = 0.0, tn = 0.0, deeper = 0, bad = 0;
    final oldByIndex = {for (final f in frame) f.index: f};
    for (final f in redrawn) {
      to += kgOf(oldByIndex[f.index]!);
      tn += kgOf(f);
      if ((f.h - oldByIndex[f.index]!.h).abs() > 1e-9) deeper++;
      if (!f.ok) bad++;
    }
    print('with the width as the constraint: steel ${(to / 1000).toStringAsFixed(2)} t -> ${(tn / 1000).toStringAsFixed(2)} t, '
        '$deeper members deepened, $bad not ok');
    for (final f in redrawn) {
      final o = oldByIndex[f.index]!;
      if ((f.h - o.h).abs() > 1e-9 || f.barsBottom != o.barsBottom || f.barsTop != o.barsTop) {
        print('  B${f.index + 1} ${(f.width * 1000).round()}x${(o.h * 1000).round()} -> ${(f.width * 1000).round()}x${(f.h * 1000).round()}  '
            'bot ${o.barsBottom} -> ${f.barsBottom}  top ${o.barsTop} -> ${f.barsTop}  '
            'links T${f.linkDia}@${f.linkSpacing.round()}  v ${f.vApplied.toStringAsFixed(2)} vs vc ${f.vConcrete.toStringAsFixed(2)}');
      }
    }
    File('/workspace/repo/docs/bar_fit.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert([
      for (final f in fit)
        {'mark': f.mark, 'width': f.width, 'h': f.h, 'asBottom': f.asBottom, 'asTop': f.asTop,
         'sheetBottom': f.designedBottom, 'sheetTop': f.designedTop,
         'barsThatFitBottom': f.fitBottom, 'barsThatFitTop': f.fitTop,
         'maxDiaForTwo': f.maxDia, 'bottomInWidth': f.bottomInWidth, 'topInWidth': f.topInWidth,
         'widthSource': f.widthSource}
    ]));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
