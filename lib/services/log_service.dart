import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

class LogEntry {
  const LogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
    this.error,
    this.stackTrace,
  });

  final DateTime timestamp;
  final LogLevel level;
  final String message;
  final String? error;
  final String? stackTrace;

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'level': level.name,
        'message': message,
        'error': error,
        'stackTrace': stackTrace,
      };

  factory LogEntry.fromJson(Map<String, dynamic> json) => LogEntry(
        timestamp: DateTime.parse(json['timestamp'] as String),
        level: LogLevel.values.byName(json['level'] as String),
        message: json['message'] as String,
        error: json['error'] as String?,
        stackTrace: json['stackTrace'] as String?,
      );
}

class LogService {
  LogService._();

  static final LogService instance = LogService._();

  static const int maxEntries = 500;

  static final RegExp _authorizationPattern = RegExp(
    r'''(authorization["']?\s*[:=]\s*)(?:[A-Za-z]+\s+)?[^\s,;"'\n]+''',
    caseSensitive: false,
  );

  static final RegExp _sensitiveValuePattern = RegExp(
    r'''(["']?\b(?:api_token|audio[_-]token|id_token|token|password|authorization)\b["']?\s*[:=]\s*)(?:"[^"]*"|'[^']*'|[^\s,;&]+)''',
    caseSensitive: false,
  );

  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_-]*\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
  );

  final List<LogEntry> _entries = <LogEntry>[];

  List<LogEntry> get entries => List<LogEntry>.unmodifiable(_entries);

  void debug(
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) =>
      add(LogLevel.debug, message, error: error, stackTrace: stackTrace);

  void info(
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) =>
      add(LogLevel.info, message, error: error, stackTrace: stackTrace);

  void warning(
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) =>
      add(LogLevel.warning, message, error: error, stackTrace: stackTrace);

  void error(
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) =>
      add(LogLevel.error, message, error: error, stackTrace: stackTrace);

  void add(
    LogLevel level,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    _entries.add(LogEntry(
      timestamp: DateTime.now(),
      level: level,
      message: redact(message),
      error: error == null ? null : redact(error.toString()),
      stackTrace: stackTrace == null ? null : redact(stackTrace.toString()),
    ));

    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
  }

  String redact(String input) {
    var output = input.replaceAllMapped(
      _authorizationPattern,
      (match) => '${match.group(1)}[redacted]',
    );

    output = output.replaceAllMapped(
      _sensitiveValuePattern,
      (match) => '${match.group(1)}[redacted]',
    );

    return output.replaceAll(_jwtPattern, '[redacted]');
  }

  String export() => _entries.map((entry) {
        final buffer = StringBuffer()
          ..write(entry.timestamp.toIso8601String())
          ..write(' [')
          ..write(entry.level.name.toUpperCase())
          ..write('] ')
          ..write(entry.message);

        if (entry.error != null) {
          buffer
            ..write('\n  error: ')
            ..write(entry.error);
        }

        if (entry.stackTrace != null) {
          buffer
            ..write('\n')
            ..write(entry.stackTrace);
        }

        return buffer.toString();
      }).join('\n\n');

  void clear() => _entries.clear();

  @visibleForTesting
  void resetForTesting() => _entries.clear();
}
