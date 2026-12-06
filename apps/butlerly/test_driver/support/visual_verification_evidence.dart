import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as path;

final class PngDimensions {
  const PngDimensions(this.width, this.height);

  final int width;
  final int height;
}

final class ValidatedVisualCapture {
  const ValidatedVisualCapture({
    required this.id,
    required this.bytes,
    required this.metadata,
  });

  final String id;
  final List<int> bytes;
  final Map<String, Object?> metadata;
}

final class ValidatedVisualEvidence {
  const ValidatedVisualEvidence({
    required this.schemaVersion,
    required this.requestedScenarioIds,
    required this.captures,
  });

  final int schemaVersion;
  final List<String> requestedScenarioIds;
  final List<ValidatedVisualCapture> captures;
}

final class VisualScreenshotCollector {
  final Map<String, List<int>> _screenshots = <String, List<int>>{};

  Map<String, List<int>> get screenshots => Map.unmodifiable(_screenshots);

  void add(String name, List<int> bytes) {
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(name)) {
      throw StateError('Unsafe screenshot identifier: $name.');
    }
    if (_screenshots.containsKey(name)) {
      throw StateError('Duplicate screenshot identifier: $name.');
    }
    parsePngDimensions(bytes, screenshotId: name);
    _screenshots[name] = List<int>.unmodifiable(bytes);
  }
}

ValidatedVisualEvidence validateVisualEvidence({
  required Map<Object?, Object?> report,
  required Map<String, List<int>> screenshots,
  required List<String> expectedScenarioIds,
}) {
  if (expectedScenarioIds.isEmpty) {
    throw StateError(
      'The requested visual-verification scenario set is empty.',
    );
  }
  if (expectedScenarioIds.toSet().length != expectedScenarioIds.length) {
    throw StateError(
      'The requested scenario set contains duplicate identifiers.',
    );
  }
  final schemaVersion = report['schemaVersion'];
  if (schemaVersion != 2) {
    throw StateError('Unsupported visual evidence schema: $schemaVersion.');
  }
  final reportedIds = _stringList(
    report['requestedScenarioIds'],
    'requestedScenarioIds',
  );
  if (!_sameOrderedValues(reportedIds, expectedScenarioIds)) {
    throw StateError(
      'Reported scenarios $reportedIds do not match requested scenarios '
      '$expectedScenarioIds.',
    );
  }
  final rawCaptures = report['captures'];
  if (rawCaptures is! List<Object?> || rawCaptures.isEmpty) {
    throw StateError('Visual verification reported no capture metadata.');
  }

  final metadataById = <String, Map<String, Object?>>{};
  for (final rawCapture in rawCaptures) {
    if (rawCapture is! Map<Object?, Object?>) {
      throw StateError('A visual verification metadata entry is invalid.');
    }
    final metadata = rawCapture.map(
      (key, value) => MapEntry(key.toString(), value),
    );
    final id = _requiredString(metadata, 'scenarioId');
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(id)) {
      throw StateError('Unsafe screenshot identifier: $id.');
    }
    if (metadataById.containsKey(id)) {
      throw StateError('Duplicate metadata identifier: $id.');
    }
    metadataById[id] = metadata;
  }

  _requireExactIdentifiers(
    kind: 'metadata',
    actual: metadataById.keys.toSet(),
    expected: expectedScenarioIds.toSet(),
  );
  _requireExactIdentifiers(
    kind: 'screenshots',
    actual: screenshots.keys.toSet(),
    expected: expectedScenarioIds.toSet(),
  );

  final captures = <ValidatedVisualCapture>[];
  for (final id in expectedScenarioIds) {
    final metadata = metadataById[id]!;
    _validateRequiredMetadata(metadata, id);
    final bytes = screenshots[id];
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Screenshot $id is missing or empty.');
    }
    final png = parsePngDimensions(bytes, screenshotId: id);
    final runtime = _requiredMap(metadata, 'verifiedRuntimeConfiguration');
    final viewport = _requiredMap(runtime, 'viewport');
    final expectedWidth = _requiredInt(viewport, 'expectedPngWidth');
    final expectedHeight = _requiredInt(viewport, 'expectedPngHeight');
    if (png.width != expectedWidth || png.height != expectedHeight) {
      throw StateError(
        'Screenshot $id dimensions ${png.width}×${png.height} do not match '
        'verified dimensions $expectedWidth×$expectedHeight.',
      );
    }
    final completedMetadata = <String, Object?>{
      ...metadata,
      'pngFilename': '$id.png',
      'pngWidth': png.width,
      'pngHeight': png.height,
      'captureCompletionStatus': 'complete',
    };
    captures.add(
      ValidatedVisualCapture(
        id: id,
        bytes: List<int>.unmodifiable(bytes),
        metadata: Map<String, Object?>.unmodifiable(completedMetadata),
      ),
    );
  }

  return ValidatedVisualEvidence(
    schemaVersion: schemaVersion as int,
    requestedScenarioIds: List<String>.unmodifiable(expectedScenarioIds),
    captures: List<ValidatedVisualCapture>.unmodifiable(captures),
  );
}

Future<void> writeValidatedVisualEvidence({
  required Directory output,
  required ValidatedVisualEvidence evidence,
}) async {
  await output.create(recursive: true);
  final conflicting = output
      .listSync()
      .where((entity) {
        final name = path.basename(entity.path);
        return name == 'manifest.json' ||
            name == '.capture-complete' ||
            name.endsWith('.png') ||
            name.endsWith('.json');
      })
      .toList(growable: false);
  if (conflicting.isNotEmpty) {
    throw StateError(
      'Capture output directory already contains visual evidence: '
      '${conflicting.map((entity) => path.basename(entity.path)).join(', ')}.',
    );
  }

  for (final capture in evidence.captures) {
    await File(
      path.join(output.path, '${capture.id}.png'),
    ).writeAsBytes(capture.bytes, flush: true);
    await File(path.join(output.path, '${capture.id}.json')).writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(capture.metadata)}\n',
      flush: true,
    );
  }

  final manifest = <String, Object?>{
    'schemaVersion': evidence.schemaVersion,
    'captureCompletionStatus': 'complete',
    'requestedScenarioIds': evidence.requestedScenarioIds,
    'captures': evidence.captures
        .map((capture) => capture.metadata)
        .toList(growable: false),
  };
  final temporaryManifest = File(
    path.join(output.path, '.manifest.json.incomplete'),
  );
  await temporaryManifest.writeAsString(
    '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
    flush: true,
  );
  await temporaryManifest.rename(path.join(output.path, 'manifest.json'));
}

PngDimensions parsePngDimensions(
  List<int> bytes, {
  required String screenshotId,
}) {
  const signature = <int>[137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < signature.length || !_sameBytes(bytes, 0, signature)) {
    throw StateError('Screenshot $screenshotId did not contain PNG data.');
  }
  var offset = signature.length;
  var sawHeader = false;
  var sawImageData = false;
  var sawEnd = false;
  int? width;
  int? height;

  while (offset < bytes.length) {
    if (bytes.length - offset < 12) {
      throw StateError(
        'Screenshot $screenshotId contains a truncated PNG chunk.',
      );
    }
    final length = _readUint32(bytes, offset);
    final typeOffset = offset + 4;
    final dataOffset = typeOffset + 4;
    final crcOffset = dataOffset + length;
    final nextOffset = crcOffset + 4;
    if (length > bytes.length || nextOffset > bytes.length) {
      throw StateError(
        'Screenshot $screenshotId contains a truncated PNG chunk.',
      );
    }
    final type = ascii.decode(bytes.sublist(typeOffset, dataOffset));
    final expectedCrc = _readUint32(bytes, crcOffset);
    final actualCrc = _crc32(bytes, typeOffset, crcOffset);
    if (expectedCrc != actualCrc) {
      throw StateError(
        'Screenshot $screenshotId contains an invalid $type CRC.',
      );
    }
    if (!sawHeader && type != 'IHDR') {
      throw StateError('Screenshot $screenshotId does not begin with IHDR.');
    }
    if (type == 'IHDR') {
      if (sawHeader || length != 13) {
        throw StateError('Screenshot $screenshotId contains an invalid IHDR.');
      }
      sawHeader = true;
      width = _readUint32(bytes, dataOffset);
      height = _readUint32(bytes, dataOffset + 4);
      if (width == 0 || height == 0) {
        throw StateError('Screenshot $screenshotId has empty PNG dimensions.');
      }
    } else if (type == 'IDAT') {
      sawImageData = true;
    } else if (type == 'IEND') {
      if (length != 0 || nextOffset != bytes.length) {
        throw StateError('Screenshot $screenshotId contains an invalid IEND.');
      }
      sawEnd = true;
    }
    offset = nextOffset;
    if (sawEnd) break;
  }

  if (!sawHeader ||
      !sawImageData ||
      !sawEnd ||
      width == null ||
      height == null) {
    throw StateError('Screenshot $screenshotId contains an incomplete PNG.');
  }
  return PngDimensions(width, height);
}

void _validateRequiredMetadata(Map<String, Object?> metadata, String id) {
  for (final field in const [
    'commitSha',
    'dataSeedVersion',
    'capturePlatform',
    'targetPlatform',
    'captureTarget',
    'flutterVersion',
    'dartVersion',
    'sourceStatus',
  ]) {
    final value = _requiredString(metadata, field);
    if (value == 'unknown') {
      throw StateError('Capture $id has unresolved metadata field $field.');
    }
  }
  if (metadata['applicationCaptureStatus'] != 'verified') {
    throw StateError('Capture $id was not application-verified.');
  }
  final requested = _requiredMap(metadata, 'requestedConfiguration');
  for (final field in const [
    'viewportWidth',
    'viewportHeight',
    'layout',
    'appearance',
    'accent',
    'locale',
    'formattingLocale',
    'textScale',
    'route',
    'applicationState',
  ]) {
    if (!requested.containsKey(field) || requested[field] == null) {
      throw StateError('Capture $id is missing requested field $field.');
    }
  }
  final runtime = _requiredMap(metadata, 'verifiedRuntimeConfiguration');
  for (final field in const [
    'viewport',
    'layoutMode',
    'tabletLandscapePromoted',
    'appearance',
    'accent',
    'themeBrightness',
    'locale',
    'formattingLocale',
    'textScale',
    'animationsDisabled',
    'systemInsetsNormalized',
    'route',
  ]) {
    if (!runtime.containsKey(field) || runtime[field] == null) {
      throw StateError('Capture $id is missing verified runtime field $field.');
    }
  }
  final viewport = _requiredMap(runtime, 'viewport');
  for (final field in const [
    'logicalWidth',
    'logicalHeight',
    'devicePixelRatio',
    'capturePixelRatio',
    'expectedPngWidth',
    'expectedPngHeight',
  ]) {
    if (viewport[field] is! num) {
      throw StateError('Capture $id has invalid viewport field $field.');
    }
  }
  final applicationState = _requiredMap(metadata, 'verifiedApplicationState');
  if (applicationState['status'] != 'ready') {
    throw StateError('Capture $id does not contain ready application state.');
  }
  final serviceState = _requiredMap(metadata, 'verifiedFinancialServiceState');
  final requestedState = requested['applicationState'];
  if (serviceState['state'] != requestedState) {
    throw StateError(
      'Capture $id financial service state does not match the request.',
    );
  }
  if (applicationState['state'] != requestedState) {
    throw StateError(
      'Capture $id rendered application state does not match the request.',
    );
  }
  final renderedFinancialState = _requiredMap(
    applicationState,
    'renderedFinancialState',
  );
  if (renderedFinancialState['status'] != 'ready' ||
      renderedFinancialState['state'] != requestedState) {
    throw StateError(
      'Capture $id does not contain verified rendered financial state.',
    );
  }
  final requiredRenderedFields = switch (requestedState) {
    'home-populated-january-2026' => const [
      'spending',
      'income',
      'net cash flow',
      'transaction count',
      'financial period',
      'recent transaction identity',
    ],
    'analysis-populated-january-2026' => const [
      'spending',
      'income',
      'net cash flow',
      'transaction count',
      'financial period',
      'availability',
    ],
    'transactions-populated' => const [
      'date range start',
      'date range end',
      'requestedPeriod',
    ],
    'review-uncategorized' => const [
      'review transaction amount',
      'review transaction identity',
      'selected review scope',
      'review action',
    ],
    _ => const <String>[],
  };
  for (final field in requiredRenderedFields) {
    final value = renderedFinancialState[field];
    if (value == null || value is String && value.isEmpty) {
      throw StateError(
        'Capture $id is missing rendered financial field $field.',
      );
    }
  }
  if (requestedState == 'transactions-populated' &&
      (!renderedFinancialState.keys.any(
            (field) =>
                field.startsWith('transaction ') && field.endsWith(' identity'),
          ) ||
          !renderedFinancialState.keys.any(
            (field) =>
                field.startsWith('transaction ') && field.endsWith(' amount'),
          ))) {
    throw StateError(
      'Capture $id is missing representative rendered transactions.',
    );
  }
}

Map<String, Object?> _requiredMap(Map<String, Object?> parent, String field) {
  final value = parent[field];
  if (value is! Map<Object?, Object?>) {
    throw StateError('Required metadata field $field is missing or invalid.');
  }
  return value.map((key, value) => MapEntry(key.toString(), value));
}

String _requiredString(Map<String, Object?> metadata, String field) {
  final value = metadata[field];
  if (value is! String || value.trim().isEmpty) {
    throw StateError('Required metadata field $field is missing or invalid.');
  }
  return value;
}

int _requiredInt(Map<String, Object?> metadata, String field) {
  final value = metadata[field];
  if (value is! num || value.toInt() != value) {
    throw StateError('Required metadata field $field is missing or invalid.');
  }
  return value.toInt();
}

List<String> _stringList(Object? value, String field) {
  if (value is! List<Object?> || value.any((item) => item is! String)) {
    throw StateError('Required metadata field $field is missing or invalid.');
  }
  return value.cast<String>();
}

void _requireExactIdentifiers({
  required String kind,
  required Set<String> actual,
  required Set<String> expected,
}) {
  final missing = expected.difference(actual);
  final unexpected = actual.difference(expected);
  if (missing.isNotEmpty || unexpected.isNotEmpty) {
    throw StateError(
      'Visual $kind mismatch; missing: ${missing.toList()..sort()}; '
      'unexpected: ${unexpected.toList()..sort()}.',
    );
  }
}

bool _sameOrderedValues(List<String> left, List<String> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

bool _sameBytes(List<int> bytes, int offset, List<int> expected) {
  if (bytes.length < offset + expected.length) return false;
  for (var index = 0; index < expected.length; index++) {
    if (bytes[offset + index] != expected[index]) return false;
  }
  return true;
}

int _readUint32(List<int> bytes, int offset) => ByteData.sublistView(
  Uint8List.fromList(bytes),
  offset,
  offset + 4,
).getUint32(0);

int _crc32(List<int> bytes, int start, int end) {
  var crc = 0xffffffff;
  for (var index = start; index < end; index++) {
    crc ^= bytes[index];
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) == 1 ? 0xedb88320 ^ (crc >> 1) : crc >> 1;
    }
  }
  return (crc ^ 0xffffffff) & 0xffffffff;
}
