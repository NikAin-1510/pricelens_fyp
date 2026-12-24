import '../models/detected_price.dart';

/// One line of text read by OCR, with how tall it was printed (in pixels).
class OcrLine {
  final String text;
  final double height;

  const OcrLine(this.text, this.height);
}

/// Picks the price out of the text recognised on a price tag.
///
/// Rules, in order:
///  1. A number on the same line as a currency symbol wins (Rp 45.000).
///  2. Otherwise the number printed biggest wins — prices are usually the
///     largest text on a tag.
///  3. The currency comes from the symbol on that line, else from a symbol
///     anywhere on the tag, else from [fallbackCurrency] (the GPS currency).
///  4. Barcode stripes are skipped, so a tall barcode is never taken for the price.
///  5. A plain "$" means the local dollar: SGD or BND when the GPS currency
///     is one of those, otherwise USD.
class PriceParser {
  PriceParser._();

  /// Checked in order, so "US$" is tested before "S$" and a bare "$" last.
  /// Short letter symbols (Ks, SR, đ) only count right next to a number.
  static final List<(RegExp, String)> _symbols = [
    (RegExp(r'\bRp\.?(?=\s?\d)|\bIDR\b', caseSensitive: false), 'IDR'),
    (RegExp(r'US\$|\bUSD\b', caseSensitive: false), 'USD'),
    (RegExp(r'S\$|\bSGD\b', caseSensitive: false), 'SGD'),
    (RegExp(r'B\$|\bBND\b', caseSensitive: false), 'BND'),
    (RegExp(r'\bRM(?=\s?\d)|\bMYR\b'), 'MYR'),
    (RegExp(r'฿|\bTHB\b|\bBaht\b', caseSensitive: false), 'THB'),
    (RegExp(r'₱|\bPHP\b', caseSensitive: false), 'PHP'),
    // Philippine shelf tags often print the peso as a plain "P" (P 53.00).
    (RegExp(r'\bP(?=\s?\d)'), 'PHP'),
    (RegExp(r'₫|(?<=\d\s?)đ|\bVND\b', caseSensitive: false), 'VND'),
    (RegExp(r'៛|\bKHR\b|\bRiels?\b', caseSensitive: false), 'KHR'),
    (RegExp(r'₭|\bLAK\b|\bKip\b', caseSensitive: false), 'LAK'),
    (RegExp(r'\bKs\.?(?=\s?\d)|(?<=\d\s?)Ks\b|\bMMK\b|\bKyats?\b'), 'MMK'),
    (RegExp(r'﷼|ر\.?\s?س|\bSR(?=\s?\d)|(?<=\d\s?)SR\b|\bSAR\b|\bRiyals?\b'), 'SAR'),
    (RegExp(r'\$'), _plainDollar),
  ];

  /// Placeholder for a "$" with no country letters in front of it.
  static const String _plainDollar = r'$';
  static const Set<String> _dollarCurrencies = {'SGD', 'USD', 'BND'};

  static final RegExp _number = RegExp(r'\d[\d.,]*\d|\d');

  /// Numbers followed by these are weights, sizes or discounts, not prices.
  static final RegExp _unitAfter = RegExp(r'^\s?(%|kg|g|ml|l|pcs|pc|cm|mm|x)\b', caseSensitive: false);

  static const int _maxWholeDigits = 9;

  /// Barcode stripes that OCR reads as a row of 1s, Is and |s.
  static final RegExp _barcode = RegExp(r'^[\s1Il|!\[\]]{5,}$');

  static DetectedPrice? parse(List<OcrLine> lines, {required String fallbackCurrency}) {
    String? resolve(String? currency) =>
        currency == _plainDollar ? (_dollarCurrencies.contains(fallbackCurrency) ? fallbackCurrency : 'USD') : currency;
    final tagCurrency = resolve(_currencyIn(lines.map((l) => l.text).join('\n'))?.$1);

    ({String display, String? currency, double height})? best;
    for (final line in lines) {
      if (_barcode.hasMatch(line.text)) continue;
      final symbol = _currencyIn(line.text);
      var numbers = _number.allMatches(line.text).toList();
      if (symbol != null) {
        // Prefer numbers after the symbol (Rp 45.000); accept "299 THB" too.
        final after = numbers.where((m) => m.start >= symbol.$2).toList();
        if (after.isNotEmpty) numbers = after;
      }
      for (final match in numbers) {
        if (_unitAfter.hasMatch(line.text.substring(match.end))) continue;
        final display = _normalise(match.group(0)!);
        if (display == null) continue;

        final better =
            best == null ||
            (symbol != null && best.currency == null) ||
            ((symbol != null) == (best.currency != null) && line.height > best.height);
        if (better) best = (display: display, currency: resolve(symbol?.$1), height: line.height);
        if (symbol != null) break; // first number after the symbol is the price
      }
    }
    if (best == null) return null;
    return DetectedPrice(originalPrice: best.display, currency: best.currency ?? tagCurrency ?? fallbackCurrency);
  }

  /// First currency found in [text] and where its symbol ends.
  static (String, int)? _currencyIn(String text) {
    for (final (pattern, currency) in _symbols) {
      final match = pattern.firstMatch(text);
      if (match != null) return (currency, match.end);
    }
    return null;
  }

  /// Turns a printed number into "45,000" / "5.90" form, or null if it
  /// cannot be a price. A separator followed by exactly 3 digits is a
  /// thousands separator (45.000, 1,299); followed by 1–2 digits it is the
  /// decimal point (5.90, 12,5).
  static String? _normalise(String raw) {
    final lastSeparator = raw.lastIndexOf(RegExp(r'[.,]'));
    var whole = raw, decimals = '';
    if (lastSeparator >= 0) {
      final tail = raw.length - lastSeparator - 1;
      if (tail == 1 || tail == 2) {
        whole = raw.substring(0, lastSeparator);
        decimals = raw.substring(lastSeparator + 1);
      } else if (tail != 3) {
        return null;
      }
    }
    whole = whole.replaceAll(RegExp(r'[.,]'), '').replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (whole.isEmpty || whole.length > _maxWholeDigits) return null;
    if (int.parse(whole) == 0 && (decimals.isEmpty || int.parse(decimals) == 0)) return null;

    final grouped = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) grouped.write(',');
      grouped.write(whole[i]);
    }
    return decimals.isEmpty ? '$grouped' : '$grouped.$decimals';
  }
}
