import 'dart:convert';
import 'dart:io';

import 'package:app/exceptions/download_exception.dart';
import 'package:app/services/download_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;

  setUpAll(() => HttpOverrides.global = null);
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zapar_download_');
  });
  tearDown(() => directory.delete(recursive: true));

  Future<HttpServer> serve(
    int statusCode, {
    String? contentType,
    String body = '',
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response..statusCode = statusCode;
      if (contentType != null) {
        response.headers.set(HttpHeaders.contentTypeHeader, contentType);
      }
      response.add(utf8.encode(body));
      await response.close();
    });
    addTearDown(() => server.close(force: true));

    return server;
  }

  String urlFor(HttpServer server, String path) =>
      'http://${server.address.address}:${server.port}$path';

  test('maps audio content types to file extensions', () {
    expect(
      downloadFileExtension('audio/flac', 'https://zap.ar/play/1?t=x'),
      '.flac',
    );
    expect(
      downloadFileExtension('audio/ogg; codecs=opus', 'https://zap.ar/play/1'),
      '.ogg',
    );
    expect(
      downloadFileExtension('audio/opus', 'https://zap.ar/play/1'),
      '.opus',
    );
    expect(
      downloadFileExtension('audio/mpeg', 'https://zap.ar/play/1'),
      '.mp3',
    );
    expect(downloadFileExtension('audio/mp4', 'https://zap.ar/play/1'), '.m4a');
    expect(downloadFileExtension('audio/aac', 'https://zap.ar/play/1'), '.m4a');
    expect(
      downloadFileExtension('audio/x-m4a', 'https://zap.ar/play/1'),
      '.m4a',
    );
    expect(downloadFileExtension('audio/wav', 'https://zap.ar/play/1'), '.wav');
    expect(
      downloadFileExtension('audio/x-wav', 'https://zap.ar/play/1'),
      '.wav',
    );
  });

  test('falls back to the URL extension and then to .bin', () {
    expect(
      downloadFileExtension('text/plain', 'https://zap.ar/files/Track.FLAC'),
      '.flac',
    );
    expect(downloadFileExtension(null, 'https://zap.ar/play/1?t=x'), '.bin');
  });

  test('streams the response into the derived extension', () async {
    final server = await serve(
      200,
      contentType: 'audio/flac',
      body: 'flac-bytes',
    );

    final path = await saveDownload(
      urlFor(server, '/play/1?t=x'),
      directory.path,
      'CACHE_1',
    );

    expect(path, '${directory.path}/CACHE_1.flac');
    expect(await File(path).readAsString(), 'flac-bytes');
    expect(findDownloadPath(directory.path, 'CACHE_1'), path);
    expect(Directory(directory.path).listSync().map((entity) => entity.path), [
      path,
    ]);
  });

  test('rejects a non-200 response without leaving a file', () async {
    final server = await serve(404, contentType: 'text/plain', body: 'missing');

    await expectLater(
      saveDownload(urlFor(server, '/play/1?t=x'), directory.path, 'CACHE_1'),
      throwsA(isA<DownloadException>()),
    );

    expect(findDownloadPath(directory.path, 'CACHE_1'), isNull);
    expect(Directory(directory.path).listSync(), isEmpty);
  });

  test('finds no path for a missing file or directory', () {
    expect(findDownloadPath(directory.path, 'CACHE_1'), isNull);
    expect(findDownloadPath('${directory.path}/missing', 'CACHE_1'), isNull);
  });
}
