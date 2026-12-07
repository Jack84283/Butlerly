import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../test_driver/support/visual_verification_evidence.dart';

const _scenarioId = 'compact-320-light-red-home-en';

void main() {
  test(
    'valid complete capture validates and writes an atomic manifest',
    () async {
      final evidence = validateVisualEvidence(
        report: _report(),
        screenshots: {_scenarioId: _png(320, 700)},
        expectedScenarioIds: const [_scenarioId],
      );
      expect(evidence.captures.single.metadata, containsPair('pngWidth', 320));
      expect(
        evidence.captures.single.metadata,
        containsPair('captureCompletionStatus', 'complete'),
      );

      final output = await Directory.systemTemp.createTemp(
        'butlerly-visual-evidence-',
      );
      addTearDown(() => output.delete(recursive: true));
      await File(
        '${output.path}/.capture-incomplete',
      ).writeAsString('incomplete');
      await writeValidatedVisualEvidence(output: output, evidence: evidence);
      expect(File('${output.path}/manifest.json').existsSync(), isTrue);
      expect(File('${output.path}/$_scenarioId.png').existsSync(), isTrue);
      expect(File('${output.path}/$_scenarioId.json').existsSync(), isTrue);
      await expectLater(
        writeValidatedVisualEvidence(output: output, evidence: evidence),
        throwsStateError,
      );
    },
  );

  test('invalid PNG signature is rejected', () {
    expect(
      () => validateVisualEvidence(
        report: _report(),
        screenshots: {
          _scenarioId: [1, 2, 3],
        },
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsStateError,
    );
  });

  test('truncated PNG is rejected', () {
    final png = _png(320, 700);
    expect(
      () => validateVisualEvidence(
        report: _report(),
        screenshots: {_scenarioId: png.sublist(0, png.length - 3)},
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsStateError,
    );
  });

  test('incorrect PNG dimensions are rejected', () {
    expect(
      () => validateVisualEvidence(
        report: _report(),
        screenshots: {_scenarioId: _png(321, 700)},
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('dimensions'),
        ),
      ),
    );
  });

  test('duplicate screenshot identifier is rejected', () {
    final collector = VisualScreenshotCollector();
    collector.add(_scenarioId, _png(320, 700));
    expect(
      () => collector.add(_scenarioId, _png(320, 700)),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('Duplicate screenshot identifier'),
        ),
      ),
    );
  });

  test('duplicate metadata identifier is rejected', () {
    final metadata = _metadata();
    expect(
      () => validateVisualEvidence(
        report: _report(captures: [metadata, metadata]),
        screenshots: {_scenarioId: _png(320, 700)},
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('Duplicate metadata identifier'),
        ),
      ),
    );
  });

  test('missing and unexpected screenshots are rejected', () {
    expect(
      () => validateVisualEvidence(
        report: _report(),
        screenshots: const {},
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsStateError,
    );
    expect(
      () => validateVisualEvidence(
        report: _report(),
        screenshots: {
          _scenarioId: _png(320, 700),
          'unexpected-scenario': _png(320, 700),
        },
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsStateError,
    );
  });

  test('missing required metadata is rejected', () {
    final metadata = _metadata()..remove('flutterVersion');
    expect(
      () => validateVisualEvidence(
        report: _report(captures: [metadata]),
        screenshots: {_scenarioId: _png(320, 700)},
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('flutterVersion'),
        ),
      ),
    );
  });

  test('empty capture collection is rejected', () {
    expect(
      () => validateVisualEvidence(
        report: _report(captures: const []),
        screenshots: const {},
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsStateError,
    );
  });

  test('incomplete application capture is rejected', () {
    final metadata = _metadata()..['applicationCaptureStatus'] = 'incomplete';
    expect(
      () => validateVisualEvidence(
        report: _report(captures: [metadata]),
        screenshots: {_scenarioId: _png(320, 700)},
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('not application-verified'),
        ),
      ),
    );
  });

  test('missing independent financial service state is rejected', () {
    final metadata = _metadata()..remove('verifiedFinancialServiceState');
    expect(
      () => validateVisualEvidence(
        report: _report(captures: [metadata]),
        screenshots: {_scenarioId: _png(320, 700)},
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('verifiedFinancialServiceState'),
        ),
      ),
    );
  });

  test('missing rendered financial value is rejected', () {
    final metadata = _metadata();
    final application =
        metadata['verifiedApplicationState']! as Map<String, Object?>;
    final rendered =
        application['renderedFinancialState']! as Map<String, Object?>;
    rendered.remove('spending');
    expect(
      () => validateVisualEvidence(
        report: _report(captures: [metadata]),
        screenshots: {_scenarioId: _png(320, 700)},
        expectedScenarioIds: const [_scenarioId],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('rendered financial field spending'),
        ),
      ),
    );
  });
}

Map<Object?, Object?> _report({List<Object?>? captures}) => <Object?, Object?>{
  'schemaVersion': 2,
  'requestedScenarioIds': const [_scenarioId],
  'captures': captures ?? <Object?>[_metadata()],
};

Map<String, Object?> _metadata() => <String, Object?>{
  'schemaVersion': 2,
  'scenarioId': _scenarioId,
  'commitSha': 'abc123',
  'dataSeedVersion': 'quiet-ledger-v2',
  'capturePlatform': 'macos',
  'targetPlatform': 'macOS',
  'captureTarget': 'macos',
  'flutterVersion': '9.9.9',
  'dartVersion': '8.8.8',
  'sourceStatus': 'clean-authoritative',
  'requestedConfiguration': <String, Object?>{
    'viewportWidth': 320,
    'viewportHeight': 700,
    'layout': 'compact',
    'appearance': 'light',
    'accent': 'butlerRed',
    'locale': 'en',
    'formattingLocale': 'en-US',
    'textScale': 1,
    'route': '/',
    'applicationState': 'home-populated-january-2026',
  },
  'verifiedRuntimeConfiguration': <String, Object?>{
    'viewport': <String, Object?>{
      'logicalWidth': 320,
      'logicalHeight': 700,
      'devicePixelRatio': 1,
      'capturePixelRatio': 1,
      'expectedPngWidth': 320,
      'expectedPngHeight': 700,
    },
    'layoutMode': 'compact',
    'tabletLandscapePromoted': false,
    'appearance': 'light',
    'accent': 'butlerRed',
    'themeBrightness': 'light',
    'locale': 'en',
    'formattingLocale': 'en-US',
    'textScale': 1,
    'animationsDisabled': true,
    'systemInsetsNormalized': true,
    'route': '/',
  },
  'verifiedFinancialServiceState': <String, Object?>{
    'state': 'home-populated-january-2026',
    'periodStart': '2026-01-01',
    'periodEnd': '2026-01-15',
    'spending': '1634.17',
    'income': '4200',
    'netCashFlow': '2565.83',
    'eligibleTransactionCount': '5',
  },
  'verifiedApplicationState': <String, Object?>{
    'status': 'ready',
    'state': 'home-populated-january-2026',
    'renderedFinancialState': <String, Object?>{
      'status': 'ready',
      'state': 'home-populated-january-2026',
      'spending': r'$1,634.17',
      'income': r'$4,200.00',
      'net cash flow': r'$2,565.83',
      'transaction count': '5',
      'financial period': 'Jan 1 – Jan 15, 2026',
      'recent transaction identity': 'Synthetic review purchase',
    },
  },
  'applicationCaptureStatus': 'verified',
};

List<int> _png(int width, int height) {
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, 6)
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);
  final bytes = BytesBuilder()
    ..add(const [137, 80, 78, 71, 13, 10, 26, 10])
    ..add(_chunk('IHDR', header.buffer.asUint8List()))
    ..add(_chunk('IDAT', const [120, 156, 3, 0, 0, 0, 0, 1]))
    ..add(_chunk('IEND', const []));
  return bytes.takeBytes();
}

List<int> _chunk(String type, List<int> data) {
  final typeBytes = type.codeUnits;
  final length = ByteData(4)..setUint32(0, data.length);
  final crcInput = <int>[...typeBytes, ...data];
  final crc = ByteData(4)..setUint32(0, _crc32(crcInput));
  return <int>[
    ...length.buffer.asUint8List(),
    ...crcInput,
    ...crc.buffer.asUint8List(),
  ];
}

int _crc32(List<int> bytes) {
  var crc = 0xffffffff;
  for (final value in bytes) {
    crc ^= value;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) == 1 ? 0xedb88320 ^ (crc >> 1) : crc >> 1;
    }
  }
  return (crc ^ 0xffffffff) & 0xffffffff;
}
