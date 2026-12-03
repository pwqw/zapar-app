import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _read(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

bool _isMessage(String key) => !key.startsWith('@');

Set<String> _messages(Map<String, dynamic> arb) =>
    arb.keys.where(_isMessage).toSet();

Set<String> _placeholders(Object? value) {
  if (value is! String) return <String>{};

  return RegExp(r'\{([a-zA-Z_][a-zA-Z0-9_]*)[,}]')
      .allMatches(value)
      .map((match) => match.group(1)!)
      .toSet();
}

void main() {
  final en = _read('lib/l10n/app_en.arb');
  final es = _read('lib/l10n/app_es.arb');

  test('both ARB files declare their locale', () {
    expect(en['@@locale'], 'en');
    expect(es['@@locale'], 'es');
  });

  test('both ARB files expose the same message keys', () {
    expect(_messages(es).difference(_messages(en)), isEmpty);
    expect(_messages(en).difference(_messages(es)), isEmpty);
  });

  test('every message is non-empty in both languages', () {
    for (final key in _messages(en)) {
      expect((en[key] as String).trim(), isNotEmpty, reason: key);
      expect((es[key] as String).trim(), isNotEmpty, reason: key);
    }
  });

  test('every message carries a description in both languages', () {
    for (final key in _messages(en)) {
      final enMeta = en['@$key'];
      final esMeta = es['@$key'];

      expect(enMeta, isA<Map>(), reason: key);
      expect(esMeta, isA<Map>(), reason: key);
      expect((enMeta as Map)['description'], isNotEmpty, reason: key);
      expect((esMeta as Map)['description'], isNotEmpty, reason: key);
    }
  });

  test('placeholders match between languages', () {
    for (final key in _messages(en)) {
      expect(
        _placeholders(es[key]),
        _placeholders(en[key]),
        reason: key,
      );
    }
  });

  test('plural messages declare their placeholders', () {
    for (final key in _messages(en)) {
      final value = en[key] as String;
      if (!value.contains(', plural,')) continue;

      final names = _placeholders(value);
      expect(names, isNotEmpty, reason: key);

      final declared =
          ((en['@$key'] as Map)['placeholders'] as Map?)?.keys.toSet() ??
              <dynamic>{};
      expect(declared.containsAll(names), isTrue, reason: key);
    }
  });

  test('no orphan metadata entries', () {
    for (final key in en.keys.where((key) => key.startsWith('@'))) {
      if (key == '@@locale') continue;
      expect(en.containsKey(key.substring(1)), isTrue, reason: key);
    }
    for (final key in es.keys.where((key) => key.startsWith('@'))) {
      if (key == '@@locale') continue;
      expect(es.containsKey(key.substring(1)), isTrue, reason: key);
    }
  });
}
