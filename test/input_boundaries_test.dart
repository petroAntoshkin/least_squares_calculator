import 'package:flutter_test/flutter_test.dart';
import 'package:least_squares_calculator/mixins/calculate_mixin.dart';
import 'package:least_squares_calculator/utils/string_utils.dart';
class Calculator with CalculateMixin {}
void main() {
  for (final input in ['', 'NaN', 'Infinity', '-Infinity', '1e309', '1e-999', 'abc']) {
    test('reject invalid input $input without mutating data', () {
      final c=Calculator();
      expect(c.addMoreValues(input,'1'),3);
      expect(c.dataLength(),0);
    });
  }
  test('signed decimal, comma and scientific notation input', () {
    final c=Calculator();
    expect(c.addMoreValues('+10000','-0,0001'),0);
    expect(c.addMoreValues('2e4','-2e-4'),0);
    expect(c.getAValue(),closeTo(-1e-8,1e-16));
  });
  test('reject underflow caused by exponent', () {
    final c=Calculator();c.powMap['x']=-10;
    expect(c.addMoreValues('1e-300','1'),3);
    expect(c.dataLength(),0);
  });
  test('two points have a fit, uncertainty needs a third point', () {
    final c=Calculator();
    c.addMoreValues('1','3');
    expect(c.getAValue().isNaN,isTrue);
    c.addMoreValues('2','5');
    expect(c.getAValue(),2);
    expect(c.getADeviation().isNaN,isTrue);
  });
  test('duplicate X rejected and clear removes old curve', () {
    final c=Calculator();c.addMoreValues('1','3');c.addMoreValues('2','5');
    expect(c.addMoreValues('1','7'),1);
    c.dataClean();c.approximationType=1;
    expect(c.graphicData.trendDots,isEmpty);
    expect(c.getADeviation().isNaN,isTrue);
  });
  test('invalid graph sizes cannot introduce zero sampling step', () {
    final c=Calculator();c.addMoreValues('1','3');c.addMoreValues('2','5');
    for (final size in [0.0,-1.0,double.infinity,double.nan]) {c.maxSize=size;}
    expect(c.graphicData.maxSize,200);
    c.maxSize=100000;
    expect(c.graphicData.trendDots.length,lessThanOrEqualTo(4097));
  });
  test('nonfinite display values do not throw', () {
    expect(StringUtils.normalizeNumberView(double.infinity),'—');
    expect(StringUtils.normalizeNumberView(double.nan),'—');
  });
}
