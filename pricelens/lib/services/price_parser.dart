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
///  1. The number printed biggest wins: prices are usually the largest text
///     on a tag, and the crossed-out old price on a sale tag is smaller.
///     A number next to a currency symbol counts as half again as big
///     (Rp 45.000), so it beats plain numbers of about the same size.
///  2. On a line with a symbol, the number written right before it wins
///     (1,435,000KHR $350 → 1,435,000 KHR), else the first one after it.
///  3. The currency comes from the symbol on that line, else from a symbol
///     anywhere on the tag, else from [fallbackCurrency] (the GPS currency).
///  4. Barcode stripes are skipped, so a tall barcode is never taken for the price.
///  5. A plain "$" means the local dollar: SGD or BND when the GPS currency
///     is one of those. In Thailand it is the baht, because text recognition
///     often reads "฿" as "$". Anywhere else it is USD.
///  6. A "B" right before a number is the baht too ("฿" read as "B").
///  7. Currency codes count even when glued to the number (45000IDR), and a
///     "$" after other letters (R$, HK$) is not taken for any dollar here.
class PriceParser {
  PriceParser._();

  /// Checked in order, so "US$" is tested before "S$" and a bare "$" last.
  /// Short letter symbols (Ks, SR, đ) only count right next to a number.
  static final List<(RegExp, String)> _symbols = [
    (RegExp(r'\bRp\.?(?=\s?\d)|' + _word('IDR'), caseSensitive: false), 'IDR'),
    (RegExp(r'US\$|' + _word('USD'), caseSensitive: false), 'USD'),
    (RegExp(r'(?<![A-Za-z])S\$|' + _word('SGD'), caseSensitive: false), 'SGD'),
    (RegExp(r'(?<![A-Za-z])B\$|' + _word('BND'), caseSensitive: false), 'BND'),
    (RegExp(r'\bRM(?=\s?\d)|' + _word('MYR')), 'MYR'),
    (RegExp('฿|${_word('THB|Ba?ht|Bath')}', caseSensitive: false), 'THB'),
    (RegExp(r'\bB(?=\s?-?\s?\d)'), 'THB'),
    (RegExp('₱|${_word('PHP')}', caseSensitive: false), 'PHP'),
    // Philippine shelf tags often print the peso as a plain "P" (P 53.00).
    (RegExp(r'\bP(?=\s?\d)'), 'PHP'),
    (RegExp(r'₫|(?<=\d\s?)đ|' + _word('VN[DĐ]'), caseSensitive: false), 'VND'),
    (RegExp('៛|${_word('KHR|Riels?')}', caseSensitive: false), 'KHR'),
    (RegExp('₭|${_word('LAK|Kip')}', caseSensitive: false), 'LAK'),
    (RegExp(r'\bKs\.?(?=\s?\d)|(?<=\d\s?)Ks\b|' + _word('MMK|Kyats?')), 'MMK'),
    (RegExp(r'﷼|ر\.?\s?س|\bSR(?=\s?\d)|(?<=\d\s?)SR\b|' + _word('SAR|Riyals?')), 'SAR'),
    (RegExp(r'(?<![A-Za-z])\$'), _plainDollar),
  ];

  /// [words] standing on their own or glued to a number ("45000IDR"), but
  /// not inside a longer word.
  static String _word(String words) => '(?<![A-Za-z])(?:$words)(?![A-Za-z])';

  /// How much bigger a number next to a currency symbol counts.
  static const double _symbolBonus = 1.5;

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
    String? resolve(String? currency) => currency == _plainDollar
        ? (_dollarCurrencies.contains(fallbackCurrency) || fallbackCurrency == 'THB' ? fallbackCurrency : 'USD')
        : currency;
    final tagCurrency = resolve(_currencyIn(lines.map((l) => l.text).join('\n'))?.currency);

    ({String display, String? currency, double score})? best;
    for (final line in lines) {
      if (_barcode.hasMatch(line.text)) continue;
      final symbol = _currencyIn(line.text);
      var numbers = _number.allMatches(line.text).toList();
      if (symbol != null) {
        // "1,435,000KHR" / "299 THB": the number right before the symbol;
        // otherwise "Rp 45.000": the first number after it.
        final before = numbers
            .where((m) => m.end <= symbol.start && line.text.substring(m.end, symbol.start).trim().isEmpty)
            .toList();
        final after = numbers.where((m) => m.start >= symbol.end).toList();
        if (before.isNotEmpty) {
          numbers = before;
        } else if (after.isNotEmpty) {
          numbers = after;
        }
      }
      for (final match in numbers) {
        if (_unitAfter.hasMatch(line.text.substring(match.end))) continue;
        final display = _normalise(match.group(0)!);
        if (display == null) continue;

        final score = line.height * (symbol != null ? _symbolBonus : 1);
        if (best == null || score > best.score) {
          best = (display: display, currency: resolve(symbol?.currency), score: score);
        }
        if (symbol != null) break; // only the number that goes with the symbol
      }
    }
    if (best == null) return null;
    return DetectedPrice(originalPrice: best.display, currency: best.currency ?? tagCurrency ?? fallbackCurrency);
  }

  /// First currency found in [text] and where its symbol starts and ends.
  static ({String currency, int start, int end})? _currencyIn(String text) {
    for (final (pattern, currency) in _symbols) {
      final match = pattern.firstMatch(text);
      if (match != null) return (currency: currency, start: match.start, end: match.end);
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
