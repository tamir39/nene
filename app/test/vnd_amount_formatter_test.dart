import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nene_app/ui/vnd_amount_formatter.dart';

TextEditingValue value(String text, {int? caret}) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: caret ?? text.length),
);

void main() {
  const formatter = VndAmountFormatter();

  test('groups as digits are typed and accepts grouped paste', () {
    var input = value('');
    for (final digit in '1000000'.split('')) {
      input = formatter.formatEditUpdate(input, value(input.text + digit));
    }
    expect(input, value('1.000.000'));
    expect(
      formatter.formatEditUpdate(value(''), value(' 5.000.000 ')),
      value('5.000.000'),
    );
    expect(VndAmountFormatter.digits(input.text), '1000000');
  });

  test(
    'regrouping keeps the caret and a directional selection at the digits',
    () {
      const selection = TextSelection(
        baseOffset: 6,
        extentOffset: 3,
        isDirectional: true,
      );
      final current = value('1.234', caret: 2);
      final edited = value('1.9234', caret: 3);
      expect(
        formatter.formatEditUpdate(current, edited),
        value('19.234', caret: 2),
      );
      final selected = formatter.formatEditUpdate(
        current,
        edited.copyWith(selection: selection),
      );
      expect(selected.text, '19.234');
      expect(selected.selection, selection.copyWith(extentOffset: 2));
    },
  );

  test('backspace and forward delete skip grouping and remove a digit', () {
    expect(
      formatter.formatEditUpdate(
        value('12.345', caret: 3),
        value('12345', caret: 2),
      ),
      value('1.345', caret: 1),
    );
    expect(
      formatter.formatEditUpdate(
        value('12.345', caret: 2),
        value('12345', caret: 2),
      ),
      value('1.245', caret: 3),
    );
  });

  test('invalid replacements do not turn decimals or signs into amounts', () {
    final selected = value(
      '1.234',
    ).copyWith(selection: const TextSelection(baseOffset: 0, extentOffset: 5));
    for (final invalid in ['1.23', '-120', '1,250', '120 VND']) {
      expect(
        formatter.formatEditUpdate(selected, value(invalid)),
        selected,
        reason: invalid,
      );
      expect(VndAmountFormatter.digits(invalid), isNull);
    }
    expect(formatter.formatEditUpdate(selected, value('')), value(''));
  });
}
