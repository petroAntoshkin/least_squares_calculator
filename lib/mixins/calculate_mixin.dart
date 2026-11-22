import 'dart:math';
import 'package:flutter/material.dart';
import 'package:least_squares_calculator/mocks/my_translations.dart';
import 'package:least_squares_calculator/models/graphic_data.dart';
import 'package:least_squares_calculator/models/point_model.dart';
import 'package:least_squares_calculator/models/pow_model.dart';
import 'package:least_squares_calculator/utils/string_utils.dart';

mixin CalculateMixin {
  final GraphicData _graphicData = GraphicData(
    gridCount: 10,
    dataDots: [],
    trendDots: [],
    showGrid: true,
    displaceX: 0.0,
    displaceY: 0.0,
    maxSize: 200.0,
    zoomFactorX: 1,
    zoomFactorY: 1,
  );
  double _factorA = .0,
      _factorB = .0,
      _deviationA = .0,
      _deviationB = .0,
      // _divider,
      _metamorphosisX = 1.0,
      _metamorphosisY = 1.0,
      // _sizeMultiplier,
      _pixelsPerPoint = 30.0;
  final _approxNames = [
    'linear',
    'parabolic',
    'pow',
    'log',
  ];
  final _dotTypes = [
    'circle',
    'square',
    'rhomb',
    'crest',
  ];
  final Map<String, int> powMap = {
    'x': 0,
    'y': 0,
  };
  final powMaximum = 10;
  static const maxDataPoints = 10000;
  static const minMagnitude = 1e-300;
  static const maxMagnitude = 1e300;

  bool _supported(double value) => value.isFinite &&
      (value == 0 || (value.abs() >= minMagnitude && value.abs() <= maxMagnitude));

  double? _parseValue(String text, int exponent) {
    final normalized = text.trim().replaceAll(',', '.');
    final base = double.tryParse(normalized);
    if (base == null || !base.isFinite) return null;
    if (base == 0 && normalized.split(RegExp('[eE]')).first.contains(RegExp('[1-9]'))) return null;
    final value = double.tryParse(StringUtils.doubleShift(
        doubleBase: base, powValue: exponent));
    return value != null && !(base != 0 && value == 0) && _supported(value) ? value : null;
  }

  // Restore in one calculation, ignoring unusable/duplicate rows. The original
  // snapshot is retained by the caller for recovery.
  int restoreValues(dynamic data) {
    if (data is! Map || data['x'] is! List || data['y'] is! List) {
      throw const FormatException('Invalid saved data');
    }
    final xs = data['x'] as List, ys = data['y'] as List;
    final points = <PointModel>[];
    final seen = <double>{};
    var skipped = (xs.length - ys.length).abs();
    for (var i = 0; i < min(xs.length, ys.length); i++) {
      final x = _parseValue('${xs[i]}', 0), y = _parseValue('${ys[i]}', 0);
      if (x == null || y == null || points.length >= maxDataPoints || !seen.add(x)) {
        skipped++;
      } else {
        points.add(PointModel(x: x, y: y));
      }
    }
    _dataList = points;
    _editIndex = -1;
    powMap['x'] = powMap['y'] = 0;
    _countAB();
    return skipped;
  }

  int _dotTypeIndex = 0;
  int _approximationType = 0;
  int _editIndex = -1;
  String _approximationName = 'linear';
  // Map<String, List<double>> _allValues = Map();
  List<PointModel> _dataList = [];
  List<Offset> _sourceAproxDots = [];
  String _language = 'en', currentXValue = '', currentYValue = '';

  String get nanString {
    return MyTranslations().getLocale(_language, 'nanMessage');
  }

  set mixinLanguage(String lan) {
    _language = lan;
  }

  ///data section
  void _initSum() {
    _factorA = _factorB = _deviationA = _deviationB = double.nan;
  }

  int get editIndex => _editIndex;

  set editIndex(int value) {
    _editIndex = value;
  }

  bool isDataEdited(int index) => _editIndex == index;

  void dataClean() {
    _dataList = [];
    _graphicData.dataDots = [];
    _graphicData.trendDots = [];
    _sourceAproxDots = [];
    _initSum();
  }

  int dataLength() => _dataList.length;

  String getAllDataString() {
    String _res = '{"data": {"x": [';
    for(int i = 0; i < _dataList.length; i++){
      if(i > 0) _res += ', ';
      _res += '"${_dataList[i].x}"';
    }
    _res += '], "y": [';
    for(int i = 0; i < _dataList.length; i++){
      if(i > 0) _res += ', ';
      _res += '"${_dataList[i].y}"';
    }
    _res += ']}}';
    return _res;
  }
  int addMoreValues(String xText, String yText) {
    final x = _parseValue(xText, powMap['x']!), y = _parseValue(yText, powMap['y']!);
    if (x == null || y == null) return 3;
    if (_editIndex < 0 && _dataList.length >= maxDataPoints) return 4;
    final error = _checkForDuplicate(x, y);
    if (error != 0) return error;
    if (_editIndex >= 0 && _editIndex < _dataList.length) {
      _dataList[_editIndex] = PointModel(x: x, y: y);
    } else {
      _dataList.add(PointModel(x: x, y: y));
    }
    _editIndex = -1;
    _countAB();
    return 0;
  }

  int _checkForDuplicate(double _x, double _y) {
    int _res = 0;
    for (int i = 0; i < _dataList.length; i++) {
      if (_x == _dataList[i].x && _editIndex != i) {
        _res = 1;
        if (_y == _dataList[i].y && _editIndex == i) _res = 2;
        return _res;
      }
    }
    return _res;
  }

  void removeOneValue(int index) {
    _dataList.removeAt(index);
    _countAB();
    // notifyListeners();
  }

  int swapData(int index) {
    final _error = _checkForDuplicate(_dataList[index].x, _dataList[index].y);
    if (_error == 0) {
      final _buffer = _dataList[index].x;
      _dataList[index].x = _dataList[index].y;
      _dataList[index].y = _buffer;
      _countAB();
    }
    return _error;
  }

  // Compensated sums of centered, scaled values avoid cancellation in
  // n*sum(x*x)-sum(x)^2 when large X values differ by a tiny amount.
  double _sum(Iterable<double> values) {
    var result = 0.0, correction = 0.0;
    for (final value in values) {
      final adjusted = value - correction;
      final next = result + adjusted;
      correction = (next - result) - adjusted;
      result = next;
    }
    return result;
  }

  void _countAB() {
    _initSum();
    _sourceAproxDots = [];
    _graphicData.trendDots = [];
    final n = _dataList.length;
    if (n >= 2) {
      final originX = _dataList.first.x, originY = _dataList.first.y;
      final scaleX = _dataList.map((p) => (p.x - originX).abs()).reduce(max);
      final spanY = _dataList.map((p) => (p.y - originY).abs()).reduce(max);
      final scaleY = spanY == 0 ? 1.0 : spanY;
      if (scaleX > 0 && scaleX.isFinite && scaleY.isFinite) {
        final u = _dataList.map((p) => (p.x - originX) / scaleX).toList();
        final v = _dataList.map((p) => (p.y - originY) / scaleY).toList();
        final meanU = _sum(u) / n, meanV = _sum(v) / n;
        final xx = _sum(u.map((x) => (x - meanU) * (x - meanU)));
        final xy = _sum(List.generate(n, (i) => (u[i] - meanU) * (v[i] - meanV)));
        if (xx > 0 && xx.isFinite) {
          final slope = xy / xx;
          _factorA = (slope * scaleY) / scaleX;
          _factorB = originY + scaleY * meanV - _factorA * (originX + scaleX * meanU);
          if (!_factorA.isFinite || !_factorB.isFinite) {
            _factorA = _factorB = double.nan;
          } else if (n > 2) {
            final residual = _sum(List.generate(n, (i) {
              final delta = v[i] - (meanV + slope * (u[i] - meanU));
              return delta * delta;
            }));
            final variance = max(0.0, residual / (n - 2));
            _deviationA = (scaleY * sqrt(variance / xx)) / scaleX;
            final meanX = originX / scaleX + meanU;
            _deviationB = scaleY * sqrt(variance) * sqrt(1 / n + meanX * meanX / xx);
          }
        }
      }
    }
    _globalRecalculation();
  }

  String getAString() => !_factorA.isFinite ? nanString : 'a = $_factorA';

  String getADeviationString() =>
      !_deviationA.isFinite ? nanString : 'σ₁ = $_deviationA';

  String getBString() => !_factorB.isFinite ? nanString : 'b = $_factorB';

  String getBDeviationString() =>
      !_deviationB.isFinite ? nanString : 'σ₂ = $_deviationB';

  double getAValue() => _factorA;

  double getADeviation() => _deviationA;

  double getBValue() => _factorB;

  double getBDeviation() => _deviationB;

  int getValuesLength() => _dataList.length;

  double getValue(String name, int index) {
    PowModel val = getValuePowModel(name, index);
    double res = double.parse(StringUtils.doubleShift(
        doubleBase: double.parse(val.base), powValue: val.powIndex));
    return res;
  }

  PowModel getValuePowModel(String flag, int index) {
    if (index == -1) return PowModel();
    final sign = flag == 'x' ? _getSign(_dataList[index].x) : _getSign(_dataList[index].y);
    String _res = flag == 'x' ? _dataList[index].x.abs().toString()
        : _dataList[index].y.abs().toString();
    int _pow = 0;
    List<String> _split =
        flag == 'x' ? _dataList[index].x.toStringAsExponential().split('e')
        : _dataList[index].y.toStringAsExponential().split('e');
    if (int.parse(_split[1]).abs() > 3) {
      _pow = int.parse(_split[1]);
      _res = _split[0];
    }
    return PowModel(base: '$sign$_res', powIndex: _pow);
  }


  set maxSize(double value) {
    if (!value.isFinite || value <= 0 || value > 100000) return;
    _graphicData.maxSize = value;
    _globalRecalculation();
  }

  String _getSign(double value) => value < 0 ? '-' : '';

  String getValueString(String flag, int index) {
    if (index < 0) {
      return '';
    }
    final sign = flag == 'x' ? _getSign(_dataList[index].x) : _getSign(_dataList[index].y);
    double res = flag == 'x' ? _dataList[index].x.abs() : _dataList[index].y.abs();
    powMap[flag] = 0;
    if (res == 0) {
      return '0';
    }
    while (res < 0.1 && powMap[flag]!.abs() < powMaximum) {
      res = double.parse(StringUtils.doubleShift(doubleBase: res, powValue: 1));
      powMap[flag] = powMap[flag]! - 1;
    }
    while ((res / 10 == res ~/ 10 && res / 10 > 0) &&
        powMap[flag]!.abs() < powMaximum) {
      res /= 10;
      // res = double.parse(StringUtils.doubleShift(doubleBase: res, powValue: -1));
      powMap[flag] = powMap[flag]! + 1;
    }
    return '$sign$res';
  }

  bool sortData(){
    if (_dataList.length < 2){
      return false;
    }
    _dataList.sort((PointModel a, PointModel b) => a.x.compareTo(b.x));
    return true;
  }

  ///graphics calculations

  int _getInitialZoom(double distance, int gridCount) {
    if (!distance.isFinite || distance <= 0) return 0;
    return ((log(gridCount / 2) - log(distance)) / log(gridCount))
        .floor().clamp(-300, 300);
  }

  double _getMaxDisplaceByAxis(String axis) => _dataList
      .map((p) => (axis == 'x' ? p.x : p.y).abs()).fold(0.0, max);

  void _fillDataPoints() {
    double _x, _y;
    _graphicData.dataDots = [];
    for (int i = 0; i < _dataList.length; i++) {
      _x = _dataList[i].x * _metamorphosisX +
          (_graphicData.maxSize) / 2 +
          _graphicData.displaceX;
      _y = (_graphicData.maxSize) / 2 -
          _dataList[i].y * _metamorphosisY +
          _graphicData.displaceY;
      _graphicData.dataDots.add(Offset(_x, _y));
    }
  }

  set dotTypeIndex(int index) {
    _dotTypeIndex = index;
    dotType = _dotTypes[index];
  }

  int get dotTypeIndex {
    return _dotTypeIndex;
  }

  set dotType(String name) {
    _graphicData.dotType = name;
  }

  String get dotType {
    return _graphicData.dotType;
  }

  set gridShow(bool value) {
    _graphicData.showGrid = value;
  }

  get pixelsPerGrid {
    return _pixelsPerPoint;
  }

  ///approximation functions
  ///
  set approximationType(int index) {
    _approximationType = index;
    _approximationName = _approxNames[_approximationType];
    _fillApproximationPoints();
  }

  int get approximationType {
    return _approximationType;
  }

  void _addDisplaceToApprox() {
    _graphicData.trendDots = [];
    for (int i = 0; i < _sourceAproxDots.length; i++) {
      _graphicData.trendDots.add(Offset(
        _sourceAproxDots[i].dx + _graphicData.displaceX,
        _sourceAproxDots[i].dy + _graphicData.displaceY,
      ));
    }
  }

  double _getFunctionValue({required String name, required double x}) {
    double _y;
    switch (name) {
      case 'parabolic':
        _y = _factorA * x * x + _factorB * x;
        break;
      case 'exponential':
        _y = exp(_factorA) * _factorB;
        break;
      case 'pow':
        _y = pow(x, _factorB) * _factorA;
        break;
      case 'hyperbolic':
        _y = _factorA / x + _factorB;
        break;
      case 'log':
        _y = _factorA * log(x) + _factorB;
        break;
      default:
        _y = x * _factorA + _factorB;
        break;
    }
    return _y;
  }

  void _fillApproximationPoints() {
    _sourceAproxDots = [];
    if (!_factorA.isFinite || !_factorB.isFinite ||
        !_metamorphosisX.isFinite || _metamorphosisX <= 0 ||
        !_metamorphosisY.isFinite || _metamorphosisY <= 0) {
      _addDisplaceToApprox();
      return;
    }
    // Sample by pixel index: a fixed upper bound, independent of numeric range.
    final samples = (2 * _graphicData.maxSize).ceil().clamp(2, 4096);
    for (var i = 0; i <= samples; i++) {
      final pixelX = -_graphicData.maxSize / 2 + 2 * _graphicData.maxSize * i / samples;
      final x = pixelX / _metamorphosisX;
      final y = _getFunctionValue(name: _approximationName, x: x);
      final point = Offset(pixelX + _graphicData.maxSize / 2,
          _graphicData.maxSize / 2 - y * _metamorphosisY);
      if (point.dx.isFinite && point.dy.isFinite) _sourceAproxDots.add(point);
    }
    _addDisplaceToApprox();
  }

  set displaceX(double value) {
    _graphicData.displaceX = value;
    _fillDataPoints();
    _addDisplaceToApprox();
  }

  double get displaceX => _graphicData.displaceX;

  set displaceY(double value) {
    _graphicData.displaceY = value;
    _fillDataPoints();
    _addDisplaceToApprox();
  }

  double get displaceY => _graphicData.displaceY;

  GraphicData get graphicData => _graphicData.cloneData();

  double get dotSize => _graphicData.dotSize;

  set dotSize(double value) {
    _graphicData.dotSize = value;
  }

  void _globalRecalculation() {
    if(_dataList.isEmpty) return;
    _pixelsPerPoint = _graphicData.maxSize / _graphicData.gridCount;
    _graphicData.zoomFactorX =
        _getInitialZoom(_getMaxDisplaceByAxis('x'), _graphicData.gridCount);
    _graphicData.zoomFactorY =
        _getInitialZoom(_getMaxDisplaceByAxis('y'), _graphicData.gridCount);
    _metamorphosisX = _pixelsPerPoint *
        pow(_graphicData.gridCount.toDouble(), _graphicData.zoomFactorX).toDouble();
    _metamorphosisY = _pixelsPerPoint *
        pow(_graphicData.gridCount.toDouble(), _graphicData.zoomFactorY).toDouble();
    _fillDataPoints();
    _fillApproximationPoints();
  }
}
