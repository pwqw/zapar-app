import 'package:app/models/welcome_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a null body is empty', () {
    final message = WelcomeMessage.fromJson({
      'body': null,
      'variables': null,
    });

    expect(message.body, isNull);
    expect(message.variables, isEmpty);
    expect(message.isEmpty, isTrue);
  });

  test('a blank body is empty', () {
    final message = WelcomeMessage.fromJson({
      'body': '   \n ',
      'variables': <Object>[],
    });

    expect(message.body, '   \n ');
    expect(message.isEmpty, isTrue);
    expect(WelcomeMessage.empty.isEmpty, isTrue);
  });

  test('parses body and declared variables', () {
    final message = WelcomeMessage.fromJson({
      'body': 'Hola {name}',
      'variables': [
        {'name': 'name', 'url': 'https://zap.ar/artists/1'},
        {'name': ' plain ', 'url': '  '},
      ],
    });

    expect(message.body, 'Hola {name}');
    expect(message.variables, hasLength(2));
    expect(message.variables.first.name, 'name');
    expect(message.variables.first.url, 'https://zap.ar/artists/1');
    expect(message.variables.last.name, 'plain');
    expect(message.variables.last.url, isNull);
    expect(message.isEmpty, isFalse);
  });

  test('drops malformed variables and non-map payloads', () {
    final message = WelcomeMessage.fromJson({
      'body': 'Hola',
      'variables': [
        null,
        'nope',
        {'url': 'https://zap.ar'},
        {'name': '   '},
        {'name': 'ok'},
      ],
    });

    expect(message.variables.map((variable) => variable.name), ['ok']);

    expect(WelcomeMessage.fromJson(null).isEmpty, isTrue);
    expect(WelcomeMessage.fromJson('body').isEmpty, isTrue);
  });
}
