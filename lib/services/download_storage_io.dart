import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String> downloadsDirectory(String hash) async {
  final documentsDir = await getApplicationDocumentsDirectory();

  return '${documentsDir.path}/$hash';
}

String downloadFilePath(String directory, String cacheKey) =>
    '$directory/$cacheKey.mp3';

bool downloadFileExists(String path) => File(path).existsSync();

Future<void> deleteDownloadFile(String path) async {
  try {
    await File(path).delete();
  } catch (_) {
    // Best-effort cleanup; the file may already be gone.
  }
}

Future<void> saveDownload(String sourceUrl, String path) async {
  final directory = File(path).parent;
  if (!directory.existsSync()) {
    directory.createSync(recursive: true);
  }

  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(sourceUrl));
    final response = await request.close();
    final bytes = <int>[];
    await response.forEach(bytes.addAll);
    await File(path).writeAsBytes(bytes);
  } finally {
    client.close();
  }
}
