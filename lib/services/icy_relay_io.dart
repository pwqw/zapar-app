import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// A loopback HTTP relay that normalizes legacy SHOUTcast v1 streams.
///
/// ExoPlayer's `DefaultHttpDataSource`, hardcoded by just_audio, rejects a
/// status line such as `ICY 200 OK` with a `ProtocolException`. The relay
/// accepts the player's request on `127.0.0.1`, opens the real socket to the
/// station, rewrites only the first response line and pipes every other byte
/// untouched.
///
/// ```
/// PHONE (everything in RAM, no server involved)
/// ┌──────────────────────────────────────────────────────────────────┐
/// │ Flutter: RadioPlayerProvider                                     │
/// │   setUrl('http://127.0.0.1:53124/s/<token>/stream')              │
/// │        │                                                         │
/// │        ▼                                                         │
/// │ just_audio → ExoPlayer → DefaultHttpDataSource   (unmodified)    │
/// │                              │  TCP 127.0.0.1:<ephemeral port>   │
/// │                              ▼                                   │
/// │                   Relay (Dart: ServerSocket + Socket)            │
/// │                   1. accept, validate token                      │
/// │                   2. open Socket to the registered origin        │
/// │                   3. read first line: "ICY 200 OK"               │
/// │                   4. rewrite it: "HTTP/1.0 200 OK"               │
/// │                   5. bidirectional pipe, headers untouched       │
/// └──────────────────────────────┬───────────────────────────────────┘
///                               │  TCP/80 (or :8000)
///                               ▼
///                     ┌─────────────────────────┐
///                     │ SHOUTcast v1            │
///                     │ ICY 200 OK              │
///                     │ audio/mpeg + icy-metaint│
///                     └─────────────────────────┘
/// ```
class IcyRelay {
  IcyRelay({
    Duration connectTimeout = const Duration(seconds: 10),
    int maxConnections = 2,
  }) : _connectTimeout = connectTimeout,
       _maxConnections = maxConnections;

  static const int _maxResponseHeadBytes = 16 * 1024;
  static const int _maxRequestHeadBytes = 8 * 1024;
  static const int _maxRedirects = 5;
  static const Duration _maxLifetime = Duration(hours: 12);
  static const Set<int> _redirectStatuses = <int>{301, 302, 303, 307, 308};

  final Duration _connectTimeout;
  final int _maxConnections;

  ServerSocket? _server;
  String? _token;
  Uri? _origin;
  final Set<_RelayConnection> _connections = <_RelayConnection>{};

  /// Test-only connector. Production resolves and screens every redirect hop;
  /// a test can point the hop at its own loopback server. Each returned socket
  /// is tracked and closed by [stop] like any other upstream connection.
  @visibleForTesting
  Future<Socket> Function(Uri target)? debugConnector;

  /// Starts (or restarts) the relay for [origin] and returns the loopback URL,
  /// or null when the relay cannot serve that origin.
  Future<Uri?> start(Uri origin) async {
    await stop();

    if (origin.scheme != 'http' || origin.host.isEmpty || origin.port == 0) {
      return null;
    }

    final token = _newToken();
    ServerSocket server;
    try {
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    } catch (_) {
      return null;
    }

    _server = server;
    _token = token;
    _origin = origin;
    server.listen(_accept, onError: (Object _) {}, cancelOnError: false);

    return Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: server.port,
      path: '/s/$token/stream',
    );
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _token = null;
    _origin = null;

    for (final connection in _connections.toList()) {
      connection.close();
    }
    _connections.clear();

    if (server != null) {
      try {
        await server.close();
      } catch (_) {
        // The socket may already be closed; stopping is best effort.
      }
    }
  }

  void _accept(Socket client) {
    final origin = _origin;
    final token = _token;
    if (_server == null || origin == null || token == null) {
      client.destroy();
      return;
    }

    if (_connections.length >= _maxConnections) {
      client.destroy();
      return;
    }

    final connection = _RelayConnection(
      client: client,
      origin: origin,
      token: token,
      connectTimeout: _connectTimeout,
      connector: debugConnector,
      onClosed: _remove,
    );
    _connections.add(connection);
    connection.start();
  }

  void _remove(_RelayConnection connection) {
    _connections.remove(connection);
  }

  static String _newToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  static bool _isAllowedTarget(Uri target, List<InternetAddress> addresses) {
    if (target.scheme != 'http' || target.host.isEmpty) return false;

    final host = target.host.toLowerCase();
    if (host == 'localhost' || host.endsWith('.localhost')) return false;
    if (host.endsWith('.local')) return false;
    if (addresses.isEmpty) return false;

    for (final address in addresses) {
      if (_isForbiddenAddress(address)) return false;
    }
    return true;
  }

  static bool _isForbiddenAddress(InternetAddress address) {
    final raw = address.rawAddress;

    if (address.type == InternetAddressType.IPv6 && raw.length == 16) {
      if (raw.every((byte) => byte == 0)) return true;
      if (raw.sublist(0, 15).every((byte) => byte == 0) && raw[15] == 1) {
        return true;
      }
      if ((raw[0] & 0xfe) == 0xfc) return true;
      if (raw[0] == 0xfe && (raw[1] & 0xc0) == 0x80) return true;
      if (raw[0] == 0xff) return true;

      final mapped =
          raw.sublist(0, 10).every((byte) => byte == 0) &&
          raw[10] == 0xff &&
          raw[11] == 0xff;
      if (mapped) return _isForbiddenIPv4(raw.sublist(12));

      final compatible =
          raw.sublist(0, 12).every((byte) => byte == 0) &&
          raw.sublist(12).any((byte) => byte != 0);
      if (compatible) return _isForbiddenIPv4(raw.sublist(12));

      return false;
    }

    if (raw.length == 4) return _isForbiddenIPv4(raw);
    return false;
  }

  static bool _isForbiddenIPv4(List<int> raw) {
    final first = raw[0];
    final second = raw[1];

    if (first == 0) return true;
    if (first == 10) return true;
    if (first == 100 && second >= 64 && second <= 127) return true;
    if (first == 127) return true;
    if (first == 169 && second == 254) return true;
    if (first == 172 && second >= 16 && second <= 31) return true;
    if (first == 192 && second == 168) return true;
    if (first >= 224) return true;

    return false;
  }
}

class _ForbiddenTargetException implements Exception {
  const _ForbiddenTargetException();
}

class _RelayConnection {
  _RelayConnection({
    required this.client,
    required this.origin,
    required this.token,
    required this.connectTimeout,
    required this.connector,
    required void Function(_RelayConnection connection) onClosed,
  }) : _onClosed = onClosed;

  final Socket client;
  final Uri origin;
  final String token;
  final Duration connectTimeout;
  final Future<Socket> Function(Uri target)? connector;
  final void Function(_RelayConnection connection) _onClosed;

  Socket? _upstream;
  StreamSubscription<List<int>>? _upstreamSubscription;
  Timer? _lifetime;
  Timer? _requestTimer;

  final List<int> _requestBytes = <int>[];
  int _requestScanned = 0;
  List<int> _pending = <int>[];
  String? _userAgent;
  bool _headParsed = false;

  final List<int> _responseBytes = <int>[];
  int _responseScanned = 0;
  bool _responseHeadParsed = false;

  Uri? _currentTarget;
  int _hop = 0;
  bool _closed = false;
  bool _flushing = false;
  bool _closePending = false;
  Timer? _closeFallback;
  final List<List<int>> _outgoing = <List<int>>[];

  void start() {
    _lifetime = Timer(IcyRelay._maxLifetime, _close);
    _requestTimer = Timer(connectTimeout, _close);

    client.listen(
      _onClientData,
      onError: (Object _, StackTrace __) => _close(),
      onDone: _close,
      cancelOnError: true,
    );
  }

  void close() => _close();

  void _onClientData(List<int> chunk) {
    if (_closed) return;

    if (_headParsed) {
      final upstream = _upstream;
      if (upstream == null) {
        _pending.addAll(chunk);
        return;
      }
      try {
        upstream.add(chunk);
      } catch (_) {
        _fail();
      }
      return;
    }

    _requestBytes.addAll(chunk);
    final end = _headEnd(_requestBytes, _requestScanned);
    if (end < 0) {
      _requestScanned = _requestBytes.length;
      if (_requestBytes.length > IcyRelay._maxRequestHeadBytes) _close();
      return;
    }

    _requestTimer?.cancel();
    _requestTimer = null;
    _headParsed = true;

    final String head;
    try {
      head = latin1.decode(_requestBytes.sublist(0, end));
    } catch (_) {
      _close();
      return;
    }

    final lines = head.split('\r\n');
    final requestLine = lines.first.split(' ');
    if (requestLine.length < 3 ||
        requestLine[0] != 'GET' ||
        requestLine[1] != '/s/$token/stream' ||
        !requestLine[2].startsWith('HTTP/')) {
      _close();
      return;
    }

    _userAgent = _headerValue(lines, 'user-agent');
    _pending = _requestBytes.sublist(end);
    _requestBytes.clear();

    unawaited(_open(origin));
  }

  Future<void> _open(Uri target) async {
    if (_closed) return;

    _currentTarget = target;
    _responseBytes.clear();
    _responseScanned = 0;
    _responseHeadParsed = false;

    Socket upstream;
    try {
      final debugConnector = connector;
      upstream = debugConnector != null
          ? await debugConnector(target)
          : await _connect(target);
    } on _ForbiddenTargetException {
      _respondWithError();
      return;
    } catch (_) {
      _fail();
      return;
    }

    if (_closed) {
      upstream.destroy();
      return;
    }

    _upstream = upstream;
    try {
      upstream.setOption(SocketOption.tcpNoDelay, true);
    } catch (_) {
      // Not every platform exposes the option; the stream works either way.
    }

    try {
      upstream.add(latin1.encode(_requestHead(target)));
      final pending = _pending;
      _pending = <int>[];
      if (pending.isNotEmpty) upstream.add(pending);
    } catch (_) {
      _fail();
      return;
    }

    _upstreamSubscription = upstream.listen(
      (chunk) {
        if (!identical(_upstream, upstream)) return;
        _onUpstreamData(chunk);
      },
      onError: (Object _, StackTrace __) {
        if (!identical(_upstream, upstream)) return;
        _fail();
      },
      onDone: () {
        if (!identical(_upstream, upstream)) return;
        if (_responseHeadParsed) {
          _close(graceful: true);
        } else {
          _fail();
        }
      },
      cancelOnError: true,
    );
  }

  Future<Socket> _connect(Uri target) async {
    final addresses = await InternetAddress.lookup(target.host);
    if (_hop > 0 && !IcyRelay._isAllowedTarget(target, addresses)) {
      throw const _ForbiddenTargetException();
    }
    if (addresses.isEmpty) {
      throw const SocketException('The host did not resolve.');
    }

    final port = target.port == 0 ? 80 : target.port;
    Object? lastError;
    for (final address in addresses) {
      try {
        return await Socket.connect(address, port, timeout: connectTimeout);
      } catch (error) {
        lastError = error;
      }
    }

    throw lastError ?? const SocketException('The host is unreachable.');
  }

  String _requestHead(Uri target) {
    final path = target.path.isEmpty ? '/' : target.path;
    final query = target.hasQuery ? '?${target.query}' : '';

    return 'GET $path$query HTTP/1.0\r\n'
        'Host: ${_hostHeader(target)}\r\n'
        'User-Agent: ${_userAgent ?? 'Zapar'}\r\n'
        'Icy-MetaData: 1\r\n'
        'Accept: */*\r\n'
        'Connection: close\r\n'
        '\r\n';
  }

  void _onUpstreamData(List<int> chunk) {
    if (_closed) return;

    if (_responseHeadParsed) {
      _writeToClient(chunk);
      return;
    }

    _responseBytes.addAll(chunk);
    final end = _headEnd(_responseBytes, _responseScanned);
    if (end < 0) {
      _responseScanned = _responseBytes.length;
      if (_responseBytes.length > IcyRelay._maxResponseHeadBytes) {
        _fail();
      }
      return;
    }

    _responseHeadParsed = true;
    final head = _responseBytes.sublist(0, end);
    final rest = _responseBytes.sublist(end);
    _responseBytes.clear();

    final location = _redirectLocation(head);
    if (location != null) {
      _followRedirect(head, location);
      return;
    }

    _writeToClient(_rewriteHead(head));
    if (rest.isNotEmpty) _writeToClient(rest);
  }

  void _followRedirect(List<int> head, String location) {
    final current = _currentTarget;
    Uri next;
    try {
      next = current == null ? Uri.parse(location) : current.resolve(location);
    } catch (_) {
      _respondWithError();
      return;
    }

    if (next.scheme == 'https') {
      _writeToClient(head);
      _close(graceful: true);
      return;
    }

    if (next.scheme != 'http' ||
        next.host.isEmpty ||
        current == null ||
        _hop >= IcyRelay._maxRedirects) {
      _respondWithError();
      return;
    }

    _hop++;
    _closeUpstream();
    unawaited(_open(next));
  }

  void _closeUpstream() {
    final upstream = _upstream;
    final subscription = _upstreamSubscription;
    _upstream = null;
    _upstreamSubscription = null;

    if (subscription != null) {
      unawaited(subscription.cancel().catchError((Object _) {}));
    }
    upstream?.destroy();
  }

  void _writeToClient(List<int> bytes) {
    if (_closed || bytes.isEmpty) return;
    _outgoing.add(bytes);
    _flushToClient();
  }

  /// A paused player stops reading, so the socket buffer fills. Holding back
  /// the next upstream chunk pushes that back to the station instead of growing
  /// an unbounded Dart buffer while the user keeps the stream paused.
  void _flushToClient() {
    if (_closed || _flushing || _outgoing.isEmpty) return;

    final subscription = _upstreamSubscription;
    final bytes = _outgoing.removeAt(0);
    try {
      client.add(bytes);
    } catch (_) {
      _fail();
      return;
    }

    _flushing = true;
    subscription?.pause();

    try {
      unawaited(
        client
            .flush()
            .then((_) {
              _flushing = false;
              if (_closed) {
                if (_closePending) _finishClose();
                return;
              }
              subscription?.resume();
              _flushToClient();
            })
            .catchError((Object _) {
              _flushing = false;
              if (_closed) {
                if (_closePending) _finishClose();
              } else {
                _fail();
              }
            }),
      );
    } catch (_) {
      _flushing = false;
      _fail();
    }
  }

  void _respondWithError() {
    if (_closed) return;
    _writeToClient(
      latin1.encode(
        'HTTP/1.0 502 Bad Gateway\r\n'
        'Connection: close\r\n'
        'Content-Length: 0\r\n'
        '\r\n',
      ),
    );
    _close(graceful: true);
  }

  void _fail() => _close();

  void _close({bool graceful = false}) {
    if (_closed) {
      if (!graceful) _destroyClient();
      return;
    }
    _closed = true;

    _lifetime?.cancel();
    _lifetime = null;
    _requestTimer?.cancel();
    _requestTimer = null;

    _closeUpstream();
    _onClosed(this);

    if (graceful && _flushing) {
      _closePending = true;
      _closeFallback = Timer(connectTimeout, _destroyClient);
      return;
    }

    _destroyOrCloseClient(graceful);
  }

  void _finishClose() {
    _closePending = false;
    _closeFallback?.cancel();
    _closeFallback = null;
    for (final bytes in _outgoing) {
      try {
        client.add(bytes);
      } catch (_) {
        break;
      }
    }
    _outgoing.clear();
    _destroyOrCloseClient(true);
  }

  void _destroyClient() {
    _closePending = false;
    _closeFallback?.cancel();
    _closeFallback = null;
    try {
      client.destroy();
    } catch (_) {
      // The socket is already gone.
    }
  }

  void _destroyOrCloseClient(bool graceful) {
    try {
      if (graceful) {
        unawaited(client.close().catchError((Object _) {}));
      } else {
        client.destroy();
      }
    } catch (_) {
      try {
        client.destroy();
      } catch (_) {
        // Closing an already destroyed socket is a no-op.
      }
    }
  }

  static int _headEnd(List<int> bytes, int from) {
    final start = from < 3 ? 0 : from - 3;
    for (var index = start; index + 3 < bytes.length; index++) {
      if (bytes[index] == 13 &&
          bytes[index + 1] == 10 &&
          bytes[index + 2] == 13 &&
          bytes[index + 3] == 10) {
        return index + 4;
      }
    }
    return -1;
  }

  static List<int> _rewriteHead(List<int> head) {
    if (head.length < 4) return head;
    if (head[0] != 0x49 || head[1] != 0x43 || head[2] != 0x59) return head;
    if (head[3] != 0x20) return head;

    return <int>[...latin1.encode('HTTP/1.0 '), ...head.sublist(4)];
  }

  static String? _redirectLocation(List<int> head) {
    final lines = latin1.decode(head).split('\r\n');
    if (lines.isEmpty) return null;

    final statusLine = lines.first.split(' ');
    if (statusLine.length < 2) return null;

    final status = int.tryParse(statusLine[1]);
    if (status == null || !IcyRelay._redirectStatuses.contains(status)) {
      return null;
    }

    return _headerValue(lines, 'location');
  }

  static String? _headerValue(List<String> lines, String name) {
    for (final line in lines.skip(1)) {
      final separator = line.indexOf(':');
      if (separator <= 0) continue;
      if (line.substring(0, separator).trim().toLowerCase() == name) {
        final value = line.substring(separator + 1).trim();
        return value.isEmpty ? null : value;
      }
    }
    return null;
  }

  static String _hostHeader(Uri uri) {
    final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    return uri.port == 80 ? host : '$host:${uri.port}';
  }
}
