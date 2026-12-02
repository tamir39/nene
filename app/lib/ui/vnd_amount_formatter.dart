import 'package:flutter/services.dart';

/// Shows whole-VND input with dot grouping and keeps edits aligned to digits.
class VndAmountFormatter extends TextInputFormatter {
  const VndAmountFormatter();

  static final _wholeAmount = RegExp(r'^(?:[0-9]+|[0-9]{1,3}(?:\.[0-9]{3})+)$');
  static final _editable = RegExp(r'^[0-9.]*$');
  static final _nonDigit = RegExp(r'[^0-9]');

  /// Returns the canonical digit string expected by the banking API.
  static String? digits(String value) {
    final text = value.trim();
    return _wholeAmount.hasMatch(text) ? text.replaceAll('.', '') : null;
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue;
    }

    final text = newValue.text.trim();
    if (!_editable.hasMatch(text)) return oldValue;
    if (digits(text) == null) {
      final inserted = _insertedText(oldValue, newValue.text);
      // Existing separators can shift during an edit. A newly added dot must
      // be part of a grouped paste so a decimal isn't interpreted as VND.
      if (inserted.contains('.') && digits(inserted) == null) return oldValue;
    }

    final previous = oldValue.text;
    final caret = newValue.selection.extentOffset;
    if (oldValue.selection.isCollapsed &&
        newValue.selection.isCollapsed &&
        caret >= 0 &&
        caret < previous.length &&
        previous.length == newValue.text.length + 1 &&
        previous[caret] == '.' &&
        previous.replaceRange(caret, caret + 1, '') == newValue.text) {
      final backspace = oldValue.selection.extentOffset == caret + 1;
      final digit = backspace ? caret - 1 : caret;
      if (digit >= 0 && digit < newValue.text.length) {
        return _group(
          TextEditingValue(
            text: newValue.text.replaceRange(digit, digit + 1, ''),
            selection: TextSelection.collapsed(offset: digit),
          ),
        );
      }
    }

    return _group(newValue);
  }

  static TextEditingValue _group(TextEditingValue value) {
    final digits = value.text.replaceAll(_nonDigit, '');
    final grouped = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) grouped.write('.');
      grouped.write(digits[i]);
    }
    final formatted = grouped.toString();
    if (formatted == value.text) return value;

    int displayOffset(int offset) {
      if (offset < 0 || offset > value.text.length) return formatted.length;
      var digitsToLeft = value.text
          .substring(0, offset)
          .replaceAll(_nonDigit, '')
          .length;
      var index = 0;
      while (index < formatted.length && digitsToLeft > 0) {
        if (formatted[index++] != '.') digitsToLeft--;
      }
      if (offset > 0 &&
          value.text[offset - 1] == '.' &&
          index < formatted.length &&
          formatted[index] == '.') {
        index++;
      }
      return index;
    }

    return TextEditingValue(
      text: formatted,
      selection: value.selection.copyWith(
        baseOffset: displayOffset(value.selection.baseOffset),
        extentOffset: displayOffset(value.selection.extentOffset),
      ),
    );
  }

  static String _insertedText(TextEditingValue oldValue, String next) {
    final previous = oldValue.text;
    final selection = oldValue.selection;
    if (selection.isValid && selection.end <= previous.length) {
      final prefix = previous.substring(0, selection.start);
      final suffix = previous.substring(selection.end);
      if (next.length >= prefix.length + suffix.length &&
          next.startsWith(prefix) &&
          next.endsWith(suffix)) {
        return next.substring(prefix.length, next.length - suffix.length);
      }
    }

    var start = 0;
    while (start < previous.length &&
        start < next.length &&
        previous[start] == next[start]) {
      start++;
    }
    var oldEnd = previous.length;
    var newEnd = next.length;
    while (oldEnd > start &&
        newEnd > start &&
        previous[oldEnd - 1] == next[newEnd - 1]) {
      oldEnd--;
      newEnd--;
    }
    return next.substring(start, newEnd);
  }
}
