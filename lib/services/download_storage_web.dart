Future<String> downloadsDirectory(String hash) async => '';

String downloadFilePath(String directory, String cacheKey) => '';

bool downloadFileExists(String path) => false;

Future<void> deleteDownloadFile(String path) async {}

Future<void> saveDownload(String sourceUrl, String path) async {}
