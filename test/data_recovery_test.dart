import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:least_squares_calculator/providers/data_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  setUp(() async { directory = await Directory.systemTemp.createTemp('lsm-recovery-'); });
  tearDown(() async { await directory.delete(recursive: true); });

  Future<DataProvider> launch() async {
    final p = DataProvider(documentsDirectory: () async => directory);
    await p.initialization;
    return p;
  }

  test('negative saved values restore on two consecutive launches', () async {
    final file = File('${directory.path}/data_snapshot.json');
    final original = jsonEncode({'data': {'x': ['10000', '20000', '30000'],
      'y': ['-0.0001', '-0.0002', '-0.0003']}});
    await file.writeAsString(original);
    for (var run = 0; run < 2; run++) {
      final p = await launch();
      expect(p.dataLength(), 3);
      expect(p.getAValue(), closeTo(-1e-8, 1e-16));
      expect(p.dataRecoveryNeeded, isFalse);
      p.dispose();
    }
    expect(await file.readAsString(), original);
  });

  test('invalid rows are skipped, source backed up and recovery is reported', () async {
    final file = File('${directory.path}/data_snapshot.json');
    final original = jsonEncode({'data': {'x': ['1', 'NaN', '2', '2', '3'],
      'y': ['3', '7', '5', '9', '7']}});
    await file.writeAsString(original);
    final p = await launch();
    expect(p.dataLength(), 3);
    expect(p.restoredRejectedRows, 2);
    expect(p.dataRecoveryNeeded, isTrue);
    expect(p.getAValue(), closeTo(2, 1e-12));
    expect(await File('${file.path}.recovery.bak').readAsString(), original);
    expect(await file.readAsString(), original);
    p.dispose();
  });

  test('broken JSON does not prevent launch and is preserved', () async {
    final file = File('${directory.path}/data_snapshot.json');
    await file.writeAsString('{broken');
    final p = await launch();
    expect(p.dataLength(), 0);
    expect(p.dataRecoveryNeeded, isTrue);
    expect(await File('${file.path}.recovery.bak').readAsString(), '{broken');
    p.dispose();
  });

  test('10000 saved points restore in one calculation', () async {
    await File('${directory.path}/data_snapshot.json').writeAsString(jsonEncode({
      'data': {'x': List.generate(10000, (i) => '${10000+i}'),
               'y': List.generate(10000, (i) => '${(10000+i)*1e-8}')}}));
    final p = await launch();
    expect(p.dataLength(), 10000);
    expect(p.getAValue(), closeTo(1e-8, 1e-16));
    expect(p.addMoreValues('50000', '0.0005'), 4);
    p.dispose();
  });
}
