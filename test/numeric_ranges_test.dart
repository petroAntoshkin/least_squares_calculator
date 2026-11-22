import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:least_squares_calculator/mixins/calculate_mixin.dart';
import 'package:least_squares_calculator/utils/string_utils.dart';

class _Calculator with CalculateMixin {}

void _worker(List<dynamic> args) {
  final port = args[0] as SendPort;
  final spec = args[1] as Map<String, dynamic>;
  try {
    if (spec.containsKey('shift')) {
      final shift = spec['shift'] as List;
      port.send({'shift': double.parse(StringUtils.doubleShift(
        doubleBase: shift[0] as double, powValue: shift[1] as int))});
      return;
    }
    final c = _Calculator();
    final watch = Stopwatch()..start();
    for (final p in spec['points'] as List) {
      c.addMoreValues('${p[0]}', '${p[1]}');
    }
    if (spec.containsKey('approximation')) {
      c.approximationType = spec['approximation'] as int;
    }
    final g = c.graphicData;
    port.send({
      'a': c.getAValue(), 'b': c.getBValue(),
      'sigmaA': c.getADeviation(), 'sigmaB': c.getBDeviation(),
      'count': c.dataLength(), 'elapsedUs': watch.elapsedMicroseconds,
      'trendCount': g.trendDots.length,
      'finiteGraph': [...g.dataDots, ...g.trendDots]
          .every((p) => p.dx.isFinite && p.dy.isFinite),
      'visibleData': g.dataDots.every((p) => p.dx >= 0 && p.dx <= g.maxSize &&
          p.dy >= 0 && p.dy <= g.maxSize),
    });
  } catch (e) {
    port.send({'exception': e.toString()});
  }
}

Future<Map<String, dynamic>> _run(Map<String, dynamic> spec) async {
  final port = ReceivePort();
  final isolate = await Isolate.spawn(_worker, [port.sendPort, spec]);
  try {
    return Map<String, dynamic>.from(await port.first.timeout(
        const Duration(seconds: 2)) as Map);
  } on TimeoutException {
    return {'timeout': true};
  } finally {
    isolate.kill(priority: Isolate.immediate);
    port.close();
  }
}

void main() {
  final report = <Map<String, dynamic>>[];
  tearDownAll(() {
    final encoded = jsonEncode(report, toEncodable: (o) => o.toString());
    final reportPath = Platform.environment['NUMERIC_RANGE_REPORT'];
    if (reportPath != null) File(reportPath).writeAsStringSync(encoded);
  });
  void scenario(String name, Map<String, dynamic> spec,
      void Function(Map<String, dynamic>) check) {
    test(name, () async {
      final result = await _run(spec);
      // JSON cannot encode NaN and infinity, so preserve them as readable strings.
      report.add({'name': name, 'result': result.map((k, v) => MapEntry(k,
        v is double && !v.isFinite ? v.toString() : v))});
      expect(result['timeout'], isNot(true), reason: 'Synchronous calculation exceeded 2 seconds');
      expect(result['exception'], isNull);
      check(result);
    });
  }
  void line(String name, List<List<num>> points, double a, double b,
      {double tolerance = 1e-10}) {
    scenario(name, {'points': points}, (r) {
      expect(r['a'], closeTo(a, tolerance));
      expect(r['b'], closeTo(b, math.max(tolerance, 1e-12)));
      expect(r['trendCount'], greaterThan(1));
      expect(r['finiteGraph'], isTrue);
      expect(r['trendCount'], lessThan(10000));
    });
  }

  line('reported range: X tens of thousands, Y ten-thousandths',
      [[10000, 0.0001], [20000, 0.0002], [30000, 0.0003]], 1e-8, 0, tolerance: 1e-16);
  line('reported range with nonzero intercept',
      [[10000, 0.0003], [20000, 0.0005], [30000, 0.0007]], 2e-8, 0.0001, tolerance: 1e-15);
  line('negative Y at reported scale',
      [[10000, -0.0001], [20000, -0.0002], [30000, -0.0003]], -1e-8, 0);
  line('negative X at reported scale',
      [[-30000, 0.0001], [-20000, 0.0002], [-10000, 0.0003]], 1e-8, 0.0004);
  line('mixed signs', [[-2, -3], [0, 1], [2, 5]], 2, 1);
  line('large offset with narrow spread',
      [[1000000000000, 1], [1000000000001, 3], [1000000000002, 5]], 2, -1999999999999);
  line('tens of thousands with narrow spread',
      [[30000, 0.0001], [30000.0001, 0.0002], [30000.0002, 0.0003]], 1, -29999.9999,
      tolerance: 1e-3);
  line('constant zero Y', [[1, 0], [2, 0], [3, 0]], 0, 0);
  line('very small finite X', [[1e-150, 1], [2e-150, 2], [3e-150, 3]], 1e150, 0,
      tolerance: 1e140);
  line('very large finite X', [[1e150, 1], [2e150, 2], [3e150, 3]], 1e-150, 0,
      tolerance: 1e-160);
  scenario('Y range is independent of point with largest X',
      {'points': [[10000, 1], [20000, 0.0001], [30000, 0.0002]]}, (r) {
    expect(r['visibleData'], isTrue);
  });
  for (final mode in [0, 1, 2, 3]) {
    scenario('graph mode $mode remains finite and bounded',
        {'points': [[10000, 0.0001], [20000, 0.0002], [30000, 0.0003]],
         'approximation': mode}, (r) {
      expect(r['finiteGraph'], isTrue);
      expect(r['trendCount'], lessThan(10000));
    });
  }
  for (final row in <List<dynamic>>[
    ['negative exponent', 12345.0, -4, 1.2345],
    ['small scientific input', 1e-7, 2, 1e-5],
    ['large scientific input', 1e21, -2, 1e19],
    ['negative scientific input', -1e-7, 2, -1e-5],
  ]) {
    scenario('decimal shift: ${row[0]}', {'shift': [row[1], row[2]]}, (r) {
      expect(r['shift'], closeTo(row[3] as double, (row[3] as double).abs() * 1e-12));
    });
  }
  for (final xe in [-12, -8, -4, 0, 4, 8, 12]) {
    for (final ye in [-12, -8, -4, 0, 4, 8, 12]) {
      final sx = math.pow(10.0, xe).toDouble();
      final sy = math.pow(10.0, ye).toDouble();
      scenario('scale grid X=1e$xe Y=1e$ye', {
        'points': List.generate(5, (i) => [(i + 1) * sx, (i + 1) * sy]),
      }, (r) {
        expect(r['a'], closeTo(sy / sx, (sy / sx).abs() * 1e-8));
        expect(r['b'], closeTo(0, sy * 1e-8));
        expect(r['finiteGraph'], isTrue);
        expect(r['trendCount'], inInclusiveRange(2, 10000));
      });
    }
  }
  scenario('1000 points at reported scale complete within limit', {
    'points': List.generate(1000, (i) => [10000 + i * 10, 0.0001 + i * 1e-7]),
  }, (r) {
    expect(r['count'], 1000);
    expect(r['a'], closeTo(1e-8, 1e-14));
    expect(r['finiteGraph'], isTrue);
  });
}
