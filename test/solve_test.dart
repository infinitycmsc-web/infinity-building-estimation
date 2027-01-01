import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('the solver on cases with a known answer', () {
    // one span, simply supported: M = wL^2/8, V = wL/2
    var r = solveRun([SpanLoad(5.0, 20.0, 1.0, const [])], ['simple', 'simple']);
    print('simple 5 m w20: M+ ${r.spanSagging[0].toStringAsFixed(2)} (want 62.50), '
        'V ${r.spanShear[0].toStringAsFixed(2)} (want 50.00), '
        'R ${r.reactions.map((x) => x.toStringAsFixed(1)).toList()}');
    // two equal spans: support moment wL^2/8 = 62.5, reactions 0.375/1.25/0.375 wL
    r = solveRun([SpanLoad(5.0, 20.0, 1.0, const []), SpanLoad(5.0, 20.0, 1.0, const [])],
        ['simple', 'interior', 'simple']);
    print('two spans: hog ${r.supportMoment.map((x) => x.toStringAsFixed(2)).toList()} (want 62.50), '
        'sag ${r.spanSagging.map((x) => x.toStringAsFixed(2)).toList()} (want 28.13), '
        'R ${r.reactions.map((x) => x.toStringAsFixed(1)).toList()} (want 37.5, 125, 37.5)');
    // point load at midspan of a simple span: M = PL/4, V = P/2
    r = solveRun([SpanLoad(6.0, 0.0, 1.0, [[100.0, 3.0]])], ['simple', 'simple']);
    print('point load: M+ ${r.spanSagging[0].toStringAsFixed(2)} (want 150.00), '
        'V ${r.spanShear[0].toStringAsFixed(2)} (want 50.00)');
    // fixed ends: M = wL^2/12 hogging both ends, sag = wL^2/24
    r = solveRun([SpanLoad(5.0, 20.0, 1.0, const [])], ['fixed', 'fixed']);
    print('fixed ends: hog ${r.supportMoment.map((x) => x.toStringAsFixed(2)).toList()} (want 41.67), '
        'sag ${r.spanSagging[0].toStringAsFixed(2)} (want 20.83)');
  });
}
