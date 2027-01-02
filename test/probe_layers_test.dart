// Probe: is every entity accounted for? Reads the real plan3.dxf, then the same
// file with the beam layer renamed to "0" (which is what his upload looked like
// to the old reader), and prints what the reader says about each layer.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/main.dart';

void main() {
  test('every layer accounted for, before and after a rename', () {
    final raw = latin1.decode(
        File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final a = analyseDxf(raw);
    // ignore: avoid_print
    print('PROBE plain: entities=${a.entityCount} beams=${a.beams.length} '
        'columns=${a.columns.length} unplaced=${a.unplaced}');
    for (final e in a.layerClasses.entries) {
      // ignore: avoid_print
      print('PROBE   ${e.key}: ${e.value}');
    }

    // the same drawing with the beam layer called "0" - the case that used to
    // vanish without a word
    final renamed = raw.replaceAll('\r\n0b12\r\n', '\r\n0\r\n');
    final b = analyseDxf(renamed);
    // ignore: avoid_print
    print('PROBE renamed 0b12->0: entities=${b.entityCount} beams=${b.beams.length} '
        'columns=${b.columns.length}');
    // ignore: avoid_print
    print('PROBE unplaced=${b.unplaced}');
    for (final e in b.layerClasses.entries) {
      if (e.key == '0') {
        // ignore: avoid_print
        print('PROBE   layer 0: ${e.value}');
      }
    }
  });
}
