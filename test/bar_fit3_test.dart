import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the design with the width as the constraint', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    for (final combo in <List<num>>[[40.0, 8], [25.0, 6]]) {
      final cover = combo[0].toDouble(), link = combo[1].toInt();
      final fit = designBeamsInWidth(rep, rows, frame, cover: cover, linkDia: link);
      var kg = 0.0, ok = 0, two = 0, deeper = 0, fail = 0;
      for (final b in fit) {
        kg += b.barKg;
        if (b.ok) ok++;
        if (b.bottomLayers == 2 || b.topLayers == 2) two++;
        if (b.h > frame.firstWhere((f) => f.index == b.index).h + 1e-9) deeper++;
        if (!b.ok) { fail++; print('  ${b.mark} fails: ${b.note} (v ${b.v.toStringAsFixed(2)} vs vc ${b.vc.toStringAsFixed(2)})'); }
      }
      print('cover ${cover.round()} links $link: steel ${(kg / 1000).toStringAsFixed(2)} t, ok $ok/${fit.length}, '
          'two layers on $two, depth raised on $deeper, failed $fail');
      if (cover == 40) {
        for (final b in fit.take(8)) {
          print('  ${b.mark} ${(b.width * 1000).round()}x${(b.h * 1000).round()} ${b.bottom} / ${b.top}'
              '  d ${b.dEff.toStringAsFixed(0)}  v ${b.v.toStringAsFixed(2)}  links T${b.linkDia}@${b.linkSpacing.round()}  ${b.barKg.toStringAsFixed(0)} kg  ${b.note}');
        }
      }
      File('/workspace/repo/docs/fitted_${cover.round()}_$link.json').writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert([
        for (final b in fit)
          {'mark': b.mark, 'width': b.width, 'h': b.h, 'bottom': b.bottom, 'bottomLayers': b.bottomLayers,
           'top': b.top, 'topLayers': b.topLayers, 'asBottom': b.asBottom, 'asTop': b.asTop,
           'd': b.dEff, 'v': b.v, 'vc': b.vc, 'linkSpacing': b.linkSpacing, 'kg': b.barKg,
           'ok': b.ok, 'note': b.note}
      ]));
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
