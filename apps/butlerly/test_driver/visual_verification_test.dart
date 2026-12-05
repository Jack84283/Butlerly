import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';
import 'package:path/path.dart' as path;

Future<void> main() async {
  final outputPath = Platform.environment['BUTLERLY_VISUAL_OUTPUT_DIR'];
  if (outputPath == null || outputPath.trim().isEmpty) {
    throw StateError(
      'BUTLERLY_VISUAL_OUTPUT_DIR must identify the capture output directory.',
    );
  }
  final output = Directory(outputPath)..createSync(recursive: true);
  final screenshotNames = <String>{};

  await integrationDriver(
    onScreenshot: (name, image, [_]) async {
      if (!RegExp(r'^[a-z0-9-]+$').hasMatch(name)) {
        throw StateError('Unsafe screenshot name: $name');
      }
      if (!_isPng(image)) {
        throw StateError('Screenshot $name did not contain PNG data.');
      }
      await File(
        path.join(output.path, '$name.png'),
      ).writeAsBytes(image, flush: true);
      screenshotNames.add(name);
      return true;
    },
    responseDataCallback: (data) async {
      final report = data?['visualVerification'];
      if (report is! Map<Object?, Object?>) {
        throw StateError('Visual verification metadata was not reported.');
      }
      final rawCaptures = report['captures'];
      if (rawCaptures is! List<Object?>) {
        throw StateError('Visual verification capture metadata is invalid.');
      }
      final captures = <Map<String, Object?>>[];
      for (final rawCapture in rawCaptures) {
        if (rawCapture is! Map<Object?, Object?>) {
          throw StateError('A visual verification metadata entry is invalid.');
        }
        final metadata = rawCapture.map(
          (key, value) => MapEntry(key.toString(), value),
        );
        final name = metadata['scenarioId'];
        if (name is! String || !screenshotNames.remove(name)) {
          throw StateError('Screenshot metadata did not match capture $name.');
        }
        metadata['file'] = '$name.png';
        await File(path.join(output.path, '$name.json')).writeAsString(
          '${const JsonEncoder.withIndent('  ').convert(metadata)}\n',
          flush: true,
        );
        captures.add(metadata);
      }
      if (screenshotNames.isNotEmpty) {
        throw StateError(
          'Missing metadata for screenshots: ${screenshotNames.join(', ')}',
        );
      }
      final manifest = <String, Object?>{
        'schemaVersion': report['schemaVersion'],
        'captures': captures,
      };
      await File(path.join(output.path, 'manifest.json')).writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
        flush: true,
      );
    },
  );
}

bool _isPng(List<int> bytes) {
  const signature = <int>[137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < signature.length) return false;
  for (var index = 0; index < signature.length; index++) {
    if (bytes[index] != signature[index]) return false;
  }
  return true;
}
