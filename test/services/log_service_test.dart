import 'package:app/services/log_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => LogService.instance.resetForTesting());
  tearDown(() => LogService.instance.resetForTesting());

  test('keeps the newest 500 entries in chronological order', () {
    for (var index = 0; index < 505; index++) {
      LogService.instance.debug('entry $index');
    }

    final entries = LogService.instance.entries;

    expect(entries, hasLength(LogService.maxEntries));
    expect(entries.first.message, 'entry 5');
    expect(entries.last.message, 'entry 504');

    for (var index = 1; index < entries.length; index++) {
      expect(
        entries[index].timestamp.isBefore(entries[index - 1].timestamp),
        isFalse,
      );
    }
  });

  test('exposes entries as an unmodifiable list', () {
    LogService.instance.info('one');

    expect(
      () => LogService.instance.entries.add(
        LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          message: 'two',
        ),
      ),
      throwsUnsupportedError,
    );
  });

  test('redacts an authorization header', () {
    expect(
      LogService.instance.redact('Authorization: Bearer abc.def.ghi'),
      'Authorization: [redacted]',
    );
    expect(
      LogService.instance.redact('Authorization: Basic dXNlcjpwYXNz'),
      'Authorization: [redacted]',
    );
  });

  test('redacts a standalone JWT', () {
    const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.signature';

    expect(LogService.instance.redact('payload $jwt'), 'payload [redacted]');
  });

  test('redacts sensitive query values but keeps the rest of the URL', () {
    expect(
      LogService.instance.redact('https://zap.ar/api?token=secret&page=2'),
      'https://zap.ar/api?token=[redacted]&page=2',
    );
  });

  test('redacts password and token values', () {
    expect(
      LogService.instance.redact('password: hunter2'),
      'password: [redacted]',
    );
    expect(
      LogService.instance.redact('audio-token=xyz'),
      'audio-token=[redacted]',
    );
    expect(
      LogService.instance.redact('{"api_token":"abc123"}'),
      '{"api_token":[redacted]}',
    );
  });

  test('leaves ordinary messages and URLs untouched', () {
    const message =
        'Could not load https://zap.ar/api/songs?page=2 for the user';

    expect(LogService.instance.redact(message), message);
  });

  test('exports a redacted plain-text report', () {
    LogService.instance.error(
      'Request failed',
      error: Exception('boom token=secret'),
      stackTrace: StackTrace.fromString('#0 main'),
    );

    final exported = LogService.instance.export();

    expect(exported, matches(RegExp(r'^\d{4}-\d{2}-\d{2}T')));
    expect(exported, contains('[ERROR] Request failed'));
    expect(exported, contains('error: Exception: boom token=[redacted]'));
    expect(exported, contains('#0 main'));
    expect(exported, isNot(contains('secret')));
  });

  test('clears every entry', () {
    LogService.instance.warning('one');
    LogService.instance.error('two');

    LogService.instance.clear();

    expect(LogService.instance.entries, isEmpty);
    expect(LogService.instance.export(), isEmpty);
  });

  test('round-trips an entry through JSON', () {
    final entry = LogEntry(
      timestamp: DateTime.parse('2026-12-03T10:11:12.000Z'),
      level: LogLevel.warning,
      message: 'careful',
      error: 'problem',
      stackTrace: '#0 main',
    );

    final restored = LogEntry.fromJson(entry.toJson());

    expect(restored.timestamp, entry.timestamp);
    expect(restored.level, entry.level);
    expect(restored.message, entry.message);
    expect(restored.error, entry.error);
    expect(restored.stackTrace, entry.stackTrace);
  });
}
