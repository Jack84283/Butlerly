import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

import '../integration_test/support/visual_verification_selection.dart';
import 'support/visual_verification_evidence.dart';

Future<void> main() async {
  final outputPath = Platform.environment['BUTLERLY_VISUAL_OUTPUT_DIR'];
  if (outputPath == null || outputPath.trim().isEmpty) {
    throw StateError(
      'BUTLERLY_VISUAL_OUTPUT_DIR must identify the capture output directory.',
    );
  }
  final output = Directory(outputPath)..createSync(recursive: true);
  final selection = Platform.environment['BUTLERLY_VISUAL_SCENARIOS'] ?? 'all';
  final expectedScenarioIds = selectVisualVerificationScenarioIds(selection);
  final screenshotCollector = VisualScreenshotCollector();

  await integrationDriver(
    onScreenshot: (name, image, [_]) async {
      if (!RegExp(r'^[a-z0-9-]+$').hasMatch(name)) {
        throw StateError('Unsafe screenshot name: $name');
      }
      screenshotCollector.add(name, image);
      return true;
    },
    responseDataCallback: (data) async {
      final report = data?['visualVerification'];
      if (report is! Map<Object?, Object?>) {
        throw StateError('Visual verification metadata was not reported.');
      }
      final evidence = validateVisualEvidence(
        report: report,
        screenshots: screenshotCollector.screenshots,
        expectedScenarioIds: expectedScenarioIds,
      );
      await writeValidatedVisualEvidence(output: output, evidence: evidence);
    },
  );
}
