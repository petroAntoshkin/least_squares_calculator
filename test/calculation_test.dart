import 'package:flutter_test/flutter_test.dart';
import 'package:least_squares_calculator/mixins/calculate_mixin.dart';

class Calculator with CalculateMixin {}

void main() {
  test('fits an exact straight line and zero residual uncertainty', () {
    final calculator = Calculator();
    for (final x in [1, 2, 3, 4]) {
      calculator.addMoreValues('$x', '${2 * x + 1}');
    }
    expect(calculator.getAValue(), closeTo(2, 1e-10));
    expect(calculator.getBValue(), closeTo(1, 1e-10));
    expect(calculator.getADeviation(), closeTo(0, 1e-10));
    expect(calculator.getBDeviation(), closeTo(0, 1e-10));
  });

  test('fits noisy data against independently calculated coefficients', () {
    final calculator = Calculator();
    for (final point in [(1, 2), (2, 3), (3, 5), (4, 4)]) {
      calculator.addMoreValues('${point.$1}', '${point.$2}');
    }
    expect(calculator.getAValue(), closeTo(0.8, 1e-10));
    expect(calculator.getBValue(), closeTo(1.5, 1e-10));
    expect(calculator.getADeviation(), closeTo(0.4242640687, 1e-9));
  });
}
