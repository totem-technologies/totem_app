import 'package:flutter/services.dart';

TextInputFormatter codePointLengthLimiter(int maxLength) =>
    TextInputFormatter.withFunction((oldValue, newValue) {
      final codePoints = newValue.text.runes;
      if (codePoints.length <= maxLength) return newValue;

      final text = String.fromCharCodes(codePoints.take(maxLength));
      return TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
        composing: TextRange.empty,
      );
    });
