import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/amount_input.dart';

void main() {
  /// Teclea [keys] de uno en uno, como el teclado del dispositivo.
  String typed(String keys) {
    var text = '';
    for (final key in keys.split('')) {
      text = sanitizeAmount('$text$key', previous: text) ?? text;
    }
    return text;
  }

  group('typing', () {
    test('digits and one decimal separator, two decimals', () {
      expect(typed('1250'), '1250');
      expect(typed('12.5'), '12.5');
      expect(typed('1.239'), '1.23');
      expect(typed('1.239.'), '1.23');
      expect(typed('.'), '0.');
      expect(typed('.5'), '0.5');
    });
    test('a comma is a decimal point; the first separator wins', () {
      expect(typed('12,5'), '12.5');
      expect(typed('1,2,3'), '1.23');
      expect(typed('1.2,3'), '1.23');
    });
    test('leading zeros collapse and nine integer digits is the limit', () {
      expect(typed('05'), '5');
      expect(typed('000'), '0');
      expect(typed('0.5'), '0.5');
      expect(typed('1234567890'), '123456789');
      expect(typed('123456789.99'), '123456789.99');
    });
    test('anything that is not a digit or a separator is ignored', () {
      expect(typed('a1b2'), '12');
      expect(typed('-5'), '5');
      expect(typed(' 7 '), '7');
    });
    test('an empty field is allowed', () {
      expect(sanitizeAmount('', previous: '7'), '');
    });
  });

  group('pasting', () {
    test(
      'thousands separators are removed, the last separator is the decimal',
      () {
        expect(sanitizeAmount('1,250.50'), '1250.50');
        expect(sanitizeAmount('1.250,50'), '1250.50');
        expect(sanitizeAmount('1,250,000'), '1250000');
        expect(sanitizeAmount('1,250'), '1250');
        expect(sanitizeAmount('1.250.000'), '1250000');
        expect(sanitizeAmount('1,250,000.50'), '1250000.50');
        expect(sanitizeAmount('12.5'), '12.5');
        expect(sanitizeAmount('12.'), '12.');
        expect(sanitizeAmount('L 1,250.50'), '1250.50');
      },
    );
    test(
      'an amount that does not fit is rejected, never trimmed in silence',
      () {
        expect(sanitizeAmount('12.345'), isNull);
        expect(sanitizeAmount('12,3456'), isNull);
        expect(sanitizeAmount('1.250,500'), isNull);
        expect(sanitizeAmount('1234567890'), isNull);
        expect(sanitizeAmount('0.125'), isNull);
      },
    );
  });

  group('formatter', () {
    const formatter = AmountInputFormatter();
    TextEditingValue value(String text) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    test('keeps the old value when the change is rejected', () {
      final result = formatter.formatEditUpdate(value('1.23'), value('1.234'));
      expect(result.text, '1.23');
    });
    test('rewrites the text and puts the cursor at the end', () {
      final result = formatter.formatEditUpdate(value(''), value('12,5'));
      expect(result.text, '12.5');
      expect(result.selection.baseOffset, 4);
    });
    test('leaves a valid edit untouched, including the cursor', () {
      const edited = TextEditingValue(
        text: '125',
        selection: TextSelection.collapsed(offset: 1),
      );
      final result = formatter.formatEditUpdate(value('15'), edited);
      expect(result, edited);
    });
  });

  group('with thousands separators', () {
    TextEditingValue edit(String before, String after, {int? caret}) =>
        const GroupedAmountFormatter().formatEditUpdate(
          TextEditingValue(
            text: before,
            selection: TextSelection.collapsed(offset: before.length),
          ),
          TextEditingValue(
            text: after,
            selection: TextSelection.collapsed(offset: caret ?? after.length),
          ),
        );

    test('they appear and go away as it is typed and deleted', () {
      var shown = const TextEditingValue();
      for (final key in '1250.5'.split('')) {
        shown = edit(shown.text, '${shown.text}$key');
      }
      expect(shown.text, '1,250.5');
      expect(shown.selection.baseOffset, 7);
      expect(ungroupAmount(shown.text), '1250.5');
      expect(edit('1,250', '1,25').text, '125');
    });

    test('deleting a comma deletes the digit before it', () {
      expect(edit('1,250', '1250', caret: 1).text, '250');
    });

    test('in the middle, the caret stays after the same digit', () {
      final value = edit('1,250', '19,250', caret: 2);
      expect(value.text, '19,250');
      expect(value.selection.baseOffset, 2);
      final longer = edit('250', '2950', caret: 2);
      expect(longer.text, '2,950');
      expect(longer.selection.baseOffset, 3);
    });

    test(
      'a pasted figure keeps its meaning, and an ambiguous one is refused',
      () {
        expect(edit('', '1,250.50').text, '1,250.50');
        expect(edit('', '1.250,50').text, '1,250.50');
        expect(edit('', '1250000').text, '1,250,000');
        expect(edit('7', '12.345').text, '7');
      },
    );

    test('the limits are the same as without them', () {
      expect(edit('123,456,789', '123,456,7890').text, '123,456,789');
      expect(edit('1,250.50', '1,250.505').text, '1,250.50');
    });
  });
}
