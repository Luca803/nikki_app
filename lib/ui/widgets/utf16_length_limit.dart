import 'package:flutter/services.dart';

/// Rejects an edit that would make the text longer than [max] UTF-16 code
/// units (so a pasted long name leaves the field as it was). The organizer
/// counts names this way; TextField.maxLength counts characters.
class Utf16LengthLimit extends TextInputFormatter {
  Utf16LengthLimit(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.text.length > max ? oldValue : newValue;
}
