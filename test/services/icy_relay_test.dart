import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app/services/icy_relay.dart';
import 'package:flutter_test/flutter_test.dart';

typedef FakeHandler =
    Future<void> Function(Socket socket, String requestHead, int index);

class FakeUpstream {
  FakeUpstream._(this._server, this._sockets);

  final ServerSocket _server;
  final List<Socket> _sockets;

  int get port => _server.port;
  Uri get origin => Uri.parse('http://127.0.0.1:$port/live');
  int get connectionCount => _sockets.length;

  static Future<FakeUpstream> start(FakeHandler handler) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final sockets = <Socket>[];
    var index = 0;

    server.listen((socket) {
      sockets.add(socket);
      final current = index++;
      unawaited(() async {
        final head = await _readHead(socket);
        await handler(socket, head, current);
      }());
    });

    return FakeUpstream._(server, sockets);
  }

  Future<void> close() async {
    for (final socket in _sockets) {
      socket.destroy();
    }
    await _server.close();
  }

  static Future<String> _readHead(Socket socket) {
    final completer = Completer<String>();
    final bytes = <int>[];

    socket.listen(
      (chunk) {
        bytes.addAll(chunk);
        final end = _headEnd(bytes);
        if (end >= 0 && !completer.isCompleted) {
          completer.complete(latin1.decode(bytes.sublist(0, end)));
        }
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete(latin1.decode(bytes));
      },
      onError: (Object _, StackTrace __) {
        if (!completer.isCompleted) completer.complete(latin1.decode(bytes));
      },
    );

    return completer.future;
  }
}

int _headEnd(List<int> bytes) {
  for (var index = 0; index + 3 < bytes.length; index++) {
    if (bytes[index] == 13 &&
        bytes[index + 1] == 10 &&
        bytes[index + 2] == 13 &&
        bytes[index + 3] == 10) {
      return index + 4;
    }
  }
  return -1;
}

void main() {
  late IcyRelay relay;
  final upstreams = <FakeUpstream>[];
  final clients = <Socket>[];

  setUp(() {
    relay = IcyRelay();
  });

  tearDown(() async {
    for (final client in clients) {
      client.destroy();
    }
    clients.clear();

    for (final upstream in upstreams) {
      await upstream.close();
    }
    upstreams.clear();

    await relay.stop();
  });

  Future<FakeUpstream> serve(FakeHandler handler) async {
    final upstream = await FakeUpstream.start(handler);
    upstreams.add(upstream);
    return upstream;
  }

  Future<Uri> startRelay(Uri origin) async {
    final url = await relay.start(origin);
    expect(url, isNotNull);
    expect(url!.host, '127.0.0.1');
    expect(url.path, matches(RegExp(r'^/s/[0-9a-f]{32}/stream$')));
    return url;
  }

  Future<Socket> openClient(Uri relayUrl) async {
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      relayUrl.port,
    );
    clients.add(socket);
    return socket;
  }

  Future<void> sendRequest(
    Socket socket,
    String path, {
    String? userAgent,
  }) async {
    final agent = userAgent == null ? '' : 'User-Agent: $userAgent\r\n';
    socket.add(
      latin1.encode(
        'GET $path HTTP/1.0\r\nHost: 127.0.0.1\r\n${agent}Accept: */*\r\n\r\n',
      ),
    );
    await socket.flush();
  }

  Future<List<int>> readAll(Socket socket) {
    final completer = Completer<List<int>>();
    final bytes = <int>[];

    socket.listen(
      (chunk) => bytes.addAll(chunk),
      onDone: () {
        if (!completer.isCompleted) completer.complete(bytes);
      },
      onError: (Object _, StackTrace __) {
        if (!completer.isCompleted) completer.complete(bytes);
      },
      cancelOnError: true,
    );

    return completer.future;
  }

  Future<void> respondAndClose(
    Socket socket,
    String head,
    List<int> body,
  ) async {
    socket.add(latin1.encode(head));
    if (body.isNotEmpty) socket.add(body);
    await socket.flush();
    await socket.close();
  }

  test('rewrites an ICY status line and forwards the body untouched', () async {
    final body = <int>[0, 1, 2, 255, 128, 10, 13, 0];
    String? requestHead;

    final upstream = await serve((socket, head, _) async {
      requestHead = head;
      await respondAndClose(
        socket,
        'ICY 200 OK\r\n'
        'icy-metaint: 8192\r\n'
        'Content-Type: audio/mpeg\r\n'
        '\r\n',
        body,
      );
    });

    final relayUrl = await startRelay(upstream.origin);
    final client = await openClient(relayUrl);
    await sendRequest(client, relayUrl.path, userAgent: 'ExoPlayer');
    final response = await readAll(client);
    final end = _headEnd(response);

    expect(end, greaterThan(0));
    expect(
      latin1.decode(response.sublist(0, end)),
      startsWith('HTTP/1.0 200 OK\r\n'),
    );
    expect(
      latin1.decode(response.sublist(0, end)),
      contains('icy-metaint: 8192'),
    );
    expect(response.sublist(end), body);
    expect(requestHead, startsWith('GET /live HTTP/1.0\r\n'));
    expect(requestHead, contains('Icy-MetaData: 1'));
    expect(requestHead, contains('User-Agent: ExoPlayer'));
    expect(requestHead, contains('Connection: close'));
  });

  test('forwards a well-formed HTTP status line unmodified', () async {
    final upstream = await serve((socket, head, _) async {
      await respondAndClose(
        socket,
        'HTTP/1.1 200 OK\r\nContent-Length: 4\r\n\r\n',
        utf8.encode('live'),
      );
    });

    final relayUrl = await startRelay(upstream.origin);
    final client = await openClient(relayUrl);
    await sendRequest(client, relayUrl.path);
    final response = await readAll(client);

    expect(latin1.decode(response), startsWith('HTTP/1.1 200 OK\r\n'));
    expect(latin1.decode(response), endsWith('live'));
  });

  test('keeps the status code of an ICY error response', () async {
    final upstream = await serve((socket, head, _) async {
      await respondAndClose(
        socket,
        'ICY 404 Not Found\r\nContent-Length: 0\r\n\r\n',
        const <int>[],
      );
    });

    final relayUrl = await startRelay(upstream.origin);
    final client = await openClient(relayUrl);
    await sendRequest(client, relayUrl.path);
    final response = await readAll(client);

    expect(latin1.decode(response), startsWith('HTTP/1.0 404 Not Found\r\n'));
  });

  test('closes a wrong path or a bad token without a response', () async {
    final upstream = await serve((socket, head, _) async {
      await respondAndClose(socket, 'HTTP/1.0 200 OK\r\n\r\n', const <int>[]);
    });
    final relayUrl = await startRelay(upstream.origin);

    final badPaths = <String>[
      '/wrong',
      '/s/${List.filled(32, 'f').join()}/stream',
      '/s/${relayUrl.path.split('/')[2]}',
    ];

    for (final path in badPaths) {
      final client = await openClient(relayUrl);
      await sendRequest(client, path);
      expect(await readAll(client), isEmpty, reason: path);
    }

    expect(upstream.connectionCount, 0);
  });

  test('refuses a third concurrent client while two are alive', () async {
    final upstream = await serve((socket, head, _) async {
      await respondAndClose(
        socket,
        'HTTP/1.0 200 OK\r\nContent-Length: 4\r\n\r\n',
        utf8.encode('body'),
      );
    });
    final relayUrl = await startRelay(upstream.origin);

    final first = await openClient(relayUrl);
    final second = await openClient(relayUrl);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final third = await openClient(relayUrl);

    expect(await readAll(third), isEmpty);

    await sendRequest(first, relayUrl.path);
    await sendRequest(second, relayUrl.path);

    expect(latin1.decode(await readAll(first)), endsWith('body'));
    expect(latin1.decode(await readAll(second)), endsWith('body'));
  });

  test('rejects a redirect to a loopback target', () async {
    final target = await serve((socket, head, _) async {
      await respondAndClose(
        socket,
        'HTTP/1.0 200 OK\r\nContent-Length: 5\r\n\r\n',
        utf8.encode('local'),
      );
    });
    final origin = await serve((socket, head, _) async {
      await respondAndClose(
        socket,
        'HTTP/1.1 302 Found\r\n'
        'Location: http://127.0.0.1:${target.port}/x\r\n'
        'Content-Length: 0\r\n'
        '\r\n',
        const <int>[],
      );
    });

    final relayUrl = await startRelay(origin.origin);
    final client = await openClient(relayUrl);
    await sendRequest(client, relayUrl.path);
    final response = await readAll(client);

    expect(latin1.decode(response), startsWith('HTTP/1.0 502 Bad Gateway'));
    expect(target.connectionCount, 0);
  });

  test('forwards an https redirect instead of following it', () async {
    for (final location in <String>[
      'https://stream.example.com/live',
      'https://stream.example.com:443/live',
    ]) {
      final upstream = await serve((socket, head, _) async {
        await respondAndClose(
          socket,
          'HTTP/1.1 302 Found\r\n'
          'Location: $location\r\n'
          'Content-Length: 0\r\n'
          '\r\n',
          const <int>[],
        );
      });

      final relayUrl = await startRelay(upstream.origin);
      final client = await openClient(relayUrl);
      await sendRequest(client, relayUrl.path);
      final response = latin1.decode(await readAll(client));

      expect(response, startsWith('HTTP/1.1 302 Found\r\n'), reason: location);
      expect(response, contains('Location: $location\r\n'), reason: location);
      expect(response, endsWith('\r\n\r\n'), reason: location);
      expect(response, isNot(contains('502')), reason: location);
    }
  });

  test('rejects a redirect to a scheme the relay cannot serve', () async {
    final upstream = await serve((socket, head, _) async {
      await respondAndClose(
        socket,
        'HTTP/1.1 302 Found\r\n'
        'Location: icy://x\r\n'
        'Content-Length: 0\r\n'
        '\r\n',
        const <int>[],
      );
    });

    final relayUrl = await startRelay(upstream.origin);
    final client = await openClient(relayUrl);
    await sendRequest(client, relayUrl.path);
    final response = await readAll(client);

    expect(latin1.decode(response), startsWith('HTTP/1.0 502 Bad Gateway'));
  });

  test('follows a redirect chain to a public-looking host', () async {
    late FakeUpstream upstream;
    final requests = <String>[];

    upstream = await serve((socket, head, index) async {
      requests.add(head.split('\r\n').first);
      if (index == 0) {
        await respondAndClose(
          socket,
          'HTTP/1.1 302 Found\r\n'
          'Location: http://stream.example.com:${upstream.port}/next\r\n'
          'Content-Length: 0\r\n'
          '\r\n',
          const <int>[],
        );
        return;
      }

      await respondAndClose(
        socket,
        'HTTP/1.0 200 OK\r\nContent-Length: 5\r\n\r\n',
        utf8.encode('final'),
      );
    });

    relay.debugConnector = (target) =>
        Socket.connect(InternetAddress.loopbackIPv4, upstream.port);

    final relayUrl = await startRelay(upstream.origin);
    final client = await openClient(relayUrl);
    await sendRequest(client, relayUrl.path);
    final response = await readAll(client);

    expect(requests, <String>['GET /live HTTP/1.0', 'GET /next HTTP/1.0']);
    expect(latin1.decode(response), endsWith('final'));
  });

  test(
    'gives up after five redirects when the station redirects itself',
    () async {
      late FakeUpstream upstream;

      upstream = await serve((socket, head, _) async {
        await respondAndClose(
          socket,
          'HTTP/1.1 302 Found\r\n'
          'Location: http://stream.example.com:${upstream.port}/loop\r\n'
          'Content-Length: 0\r\n'
          '\r\n',
          const <int>[],
        );
      });

      relay.debugConnector = (target) =>
          Socket.connect(InternetAddress.loopbackIPv4, upstream.port);

      final relayUrl = await startRelay(upstream.origin);
      final client = await openClient(relayUrl);
      await sendRequest(client, relayUrl.path);
      final response = await readAll(client);

      expect(latin1.decode(response), startsWith('HTTP/1.0 502 Bad Gateway'));
      expect(upstream.connectionCount, 6);
    },
  );

  test('ends the client stream when the upstream closes the socket', () async {
    final upstream = await serve((socket, head, _) async {
      await respondAndClose(
        socket,
        'HTTP/1.0 200 OK\r\nContent-Length: 4\r\n\r\n',
        utf8.encode('done'),
      );
    });

    final relayUrl = await startRelay(upstream.origin);
    final client = await openClient(relayUrl);
    await sendRequest(client, relayUrl.path);
    final response = await readAll(client);

    expect(latin1.decode(response), endsWith('done'));
  });
}
