/// Whole numbers the way Turkish users type them: 80000, 80.000 or 80 000.
///
/// A dot only ever groups thousands, so "80.000" is eighty thousand, and an
/// ambiguous "80.00" is rejected instead of being read as 80. Decimals, signs
/// and more than 15 digits (beyond exact integers on the web) are rejected.
int? parseTurkishInteger(String input) {
  final token = input.trim().replaceAll(RegExp(r'[\s  ]'), '');
  final digits = RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(token)
      ? token.replaceAll('.', '')
      : token;
  if (!RegExp(r'^\d{1,15}$').hasMatch(digits)) return null;
  return int.parse(digits);
}

/// Money the way Turkish users type it, as exact kuruş: "2.086,37",
/// "2086,37", "2 086,37" and "2086.37" all read 2.086,37 TL.
int? parseTurkishMoney(String input) => _parseScaled(input, 2);

/// Litres as exact thousandths of a litre: "40,520" and "40.520" read
/// 40,520 L.
int? parseTurkishLiters(String input) => _parseScaled(input, 3, volume: true);

/// Only digits, one decimal mark and thousands separators are read. A comma
/// is the decimal mark and dots before it group thousands; with dots alone,
/// up to [scale] digits after a single dot are decimals, and money also reads
/// "2.086" as thousands. Letters, signs, currency and unit marks are refused
/// instead of guessed at, so a mistyped "1O0" never quietly becomes 100.
int? _parseScaled(String input, int scale, {bool volume = false}) {
  // \s also covers the no-break spaces of pasted or formatted numbers.
  final token = input.replaceAll(RegExp(r'\s'), '');
  if (!RegExp(r'^[0-9.,]+$').hasMatch(token)) return null;
  final grouped = RegExp(r'^\d{1,3}(?:\.\d{3})+$');
  String whole;
  String fraction;
  if (token.contains(',')) {
    if (','.allMatches(token).length != 1) return null;
    final split = token.split(',');
    whole = split.first;
    fraction = split.last;
    if (whole.contains('.') && !grouped.hasMatch(whole)) return null;
    whole = whole.replaceAll('.', '');
  } else if (token.contains('.')) {
    final split = token.split('.');
    if (split.length == 2 && split.last.length <= scale) {
      whole = split.first;
      fraction = split.last;
    } else if (!volume && grouped.hasMatch(token)) {
      whole = token.replaceAll('.', '');
      fraction = '';
    } else {
      return null;
    }
  } else {
    whole = token;
    fraction = '';
  }
  if (!RegExp(r'^\d+$').hasMatch(whole) ||
      (fraction.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fraction)) ||
      fraction.length > scale) {
    return null;
  }
  // Beyond 15 digits the scaled value would wrap, or lose exactness on the
  // web; no form takes such a number.
  if (whole.length + scale > 15) return null;
  final multiplier = scale == 2 ? 100 : 1000;
  final integer = int.tryParse(whole);
  if (integer == null) return null;
  return integer * multiplier + int.parse(fraction.padRight(scale, '0'));
}
