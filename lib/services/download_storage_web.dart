Future<String> downloadsDirectory(String hash) async => '';

String? findDownloadPath(String directory, String cacheKey) => null;

bool downloadFileExists(String path) => false;

Future<void> deleteDownloadFile(String path) async {}

Future<String> saveDownload(
  String sourceUrl,
  String directory,
  String cacheKey,
) async => throw UnsupportedError('Downloads are not supported on the web.');
