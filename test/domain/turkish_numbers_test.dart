import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/domain/domain.dart';

void main() {
  group('whole numbers', () {
    test('read a dot as a thousands separator', () {
      expect(parseTurkishInteger('80000'), 80000);
      expect(parseTurkishInteger('80.000'), 80000);
      expect(parseTurkishInteger('1.234.567'), 1234567);
      expect(parseTurkishInteger(' 80 000 '), 80000);
      expect(parseTurkishInteger('80 000'), 80000);
      expect(parseTurkishInteger('0'), 0);
    });

    test('reject what cannot be a whole count', () {
      for (final text in [
        '',
        '80.00',
        '80,5',
        '1.2345',
        '12.34.567',
        '-5',
        '1e5',
        'NaN',
        'Infinity',
        '9' * 16,
      ]) {
        expect(parseTurkishInteger(text), isNull, reason: text);
      }
    });
  });

  group('money', () {
    test('reads exact kuruş with either decimal mark', () {
      expect(parseTurkishMoney('2.086,37'), 208637);
      expect(parseTurkishMoney('2086,37'), 208637);
      expect(parseTurkishMoney('2 086,37'), 208637);
      expect(parseTurkishMoney(' 2 086,37 '), 208637);
      expect(parseTurkishMoney('2 086,37'), 208637);
      expect(parseTurkishMoney('2086.37'), 208637);
      expect(parseTurkishMoney('1.234,56'), 123456);
      expect(parseTurkishMoney('51,4'), 5140);
      expect(parseTurkishMoney('100'), 10000);
    });

    test('reads a dot followed by three digits as thousands', () {
      expect(parseTurkishMoney('2.086'), 208600);
      expect(parseTurkishMoney('1.234.567'), 123456700);
    });

    test('refuses letters, signs and marks instead of repairing them', () {
      for (final text in [
        '',
        '1O0',
        '12,4O',
        '2.O86,37',
        'SHELL',
        '₺100',
        '100 TL',
        '*2.086,37',
        '-50,00',
        '+50',
        '2..086,37',
        '1,2,3',
        '12,345',
        '20.86.37',
      ]) {
        expect(parseTurkishMoney(text), isNull, reason: text);
      }
    });
  });

  group('litres', () {
    test('keep three decimal places with either decimal mark', () {
      expect(parseTurkishLiters('40,520'), 40520);
      expect(parseTurkishLiters('40.520'), 40520);
      expect(parseTurkishLiters('0,750'), 750);
      expect(parseTurkishLiters('40,5'), 40500);
      expect(parseTurkishLiters('45'), 45000);
    });

    test('refuse units, letters and a fourth decimal', () {
      for (final text in [
        '40,520 L',
        '40,520 LT',
        '4O,5',
        '40,5205',
        '1.234.5',
      ]) {
        expect(parseTurkishLiters(text), isNull, reason: text);
      }
    });
  });

  test('money and litres refuse digit strings that would wrap', () {
    expect(parseTurkishMoney('922337203685477580'), isNull);
    expect(parseTurkishMoney('1234567890123'), 123456789012300);
    expect(parseTurkishLiters('123456789012'), 123456789012000);
    expect(parseTurkishLiters('1234567890123'), isNull);
  });
}
