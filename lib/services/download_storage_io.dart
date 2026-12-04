import 'dart:io';

import 'package:app/exceptions/download_exception.dart';
import 'package:path_provider/path_provider.dart';

Future<String> downloadsDirectory(String hash) async {
  final documentsDir = await getApplicationDocumentsDirectory();

  return '${documentsDir.path}/$hash';
}

const _extensionsByContentType = <String, String>{
  'audio/flac': '.flac',
  'audio/ogg': '.ogg',
  'audio/opus': '.opus',
  'audio/mpeg': '.mp3',
  'audio/mp4': '.m4a',
  'audio/aac': '.m4a',
  'audio/x-m4a': '.m4a',
  'audio/wav': '.wav',
  'audio/x-wav': '.wav',
};

String downloadFileExtension(String? contentType, String sourceUrl) {
  final mediaType = contentType?.split(';').first.trim().toLowerCase();
  final mapped = _extensionsByContentType[mediaType];

  if (mapped != null) return mapped;

  final path = (Uri.tryParse(sourceUrl)?.path ?? sourceUrl).toLowerCase();
  final match = RegExp(r'\.([a-z0-9]{1,5})$').firstMatch(path);

  return match == null ? '.bin' : '.${match.group(1)}';
}

String? findDownloadPath(String directory, String cacheKey) {
  final dir = Directory(directory);

  if (!dir.existsSync()) return null;

  for (final entity in dir.listSync()) {
    if (entity is! File) continue;

    final name = entity.path.split(Platform.pathSeparator).last;

    if (name.startsWith('$cacheKey.')) return entity.path;
  }

  return null;
}

bool downloadFileExists(String path) => File(path).existsSync();

Future<void> deleteDownloadFile(String path) async {
  try {
    await File(path).delete();
  } catch (_) {
    // Best-effort cleanup; the file may already be gone.
  }
}

Future<String> saveDownload(
  String sourceUrl,
  String directory,
  String cacheKey,
) async {
  final dir = Directory(directory);

  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }

  final partial = File('${dir.path}/.$cacheKey.part');
  final client = HttpClient();

  try {
    final request = await client.getUrl(Uri.parse(sourceUrl));
    final response = await request.close();

    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();

      throw DownloadException(statusCode: response.statusCode);
    }

    final sink = partial.openWrite();

    await sink.addStream(response);
    await sink.close();

    final extension = downloadFileExtension(
      response.headers.value(HttpHeaders.contentTypeHeader),
      sourceUrl,
    );

    return (await partial.rename('${dir.path}/$cacheKey$extension')).path;
  } catch (_) {
    await deleteDownloadFile(partial.path);

    rethrow;
  } finally {
    client.close();
  }
}
