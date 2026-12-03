import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es');
    await initializeDateFormatting('en');
  });

  test('formats a fixed date with the Spanish month', () {
    final formatted = DateFormat.yMMMd('es').format(DateTime(2020, 1, 15));

    expect(formatted, contains('ene'));
  });

  test('formats the same date with the English month', () {
    final formatted = DateFormat.yMMMd('en').format(DateTime(2020, 1, 15));

    expect(formatted, contains('Jan'));
  });
}
