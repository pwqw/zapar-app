import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

const String _defaultFormFactor = 'phone';
const String _screenshotDirectory = 'integration_test/screenshots';
const String _definesFileName = 'screenshot_defines.json';

String _resolveFormFactor() {
  const String define = String.fromEnvironment('FORM_FACTOR');
  if (define.isNotEmpty) {
    return define;
  }

  final String environment = Platform.environment['FORM_FACTOR'] ?? '';
  if (environment.isNotEmpty) {
    return environment;
  }

  final File definesFile = File(_definesFileName);
  if (definesFile.existsSync()) {
    try {
      final Object? decoded = jsonDecode(definesFile.readAsStringSync());
      if (decoded is Map<String, dynamic>) {
        final Object? value = decoded['FORM_FACTOR'];
        if (value is String && value.isNotEmpty) {
          return value;
        }
      }
    } on Exception {
      return _defaultFormFactor;
    }
  }

  return _defaultFormFactor;
}

String _fileNameFor(String formFactor, String screenshotName) {
  final safeFormFactor = formFactor.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');
  final safeName = screenshotName.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '-');

  return '$_screenshotDirectory/$safeFormFactor-$safeName.png';
}

Future<void> main() async {
  final String formFactor = _resolveFormFactor();

  await integrationDriver(
    onScreenshot:
        (String name, List<int> image, [Map<String, Object?>? args]) async {
          final file = File(_fileNameFor(formFactor, name));
          await file.parent.create(recursive: true);
          await file.writeAsBytes(image, flush: true);

          return true;
        },
  );
}
