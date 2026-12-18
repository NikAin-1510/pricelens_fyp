/// One supported currency. [fallbackRate] is units per 1 MYR, used only
/// until live rates have been downloaded once.
typedef CurrencyInfo = ({String code, String symbol, String name, String country, String flag, double fallbackRate});

/// A country a trip can be in, and the currency used there.
typedef Destination = ({String countryCode, String country, String currency});

/// Static currency reference data. Home currency is MYR; supported foreign
/// currencies cover every ASEAN country, plus USD and the Saudi riyal for
/// Umrah and Hajj travellers.
class CurrencyData {
  CurrencyData._();

  static const String home = 'MYR';

  /// Home currency first, then foreign currencies.
  static const List<CurrencyInfo> currencies = [
    (code: 'MYR', symbol: 'RM', name: 'Malaysian Ringgit', country: 'Malaysia', flag: '🇲🇾', fallbackRate: 1),
    (code: 'SGD', symbol: r'S$', name: 'Singapore Dollar', country: 'Singapore', flag: '🇸🇬', fallbackRate: 0.313),
    (code: 'IDR', symbol: 'Rp', name: 'Indonesian Rupiah', country: 'Indonesia', flag: '🇮🇩', fallbackRate: 4415),
    (code: 'THB', symbol: '฿', name: 'Thai Baht', country: 'Thailand', flag: '🇹🇭', fallbackRate: 8.26),
    (code: 'PHP', symbol: '₱', name: 'Philippine Peso', country: 'Philippines', flag: '🇵🇭', fallbackRate: 15.55),
    (code: 'VND', symbol: '₫', name: 'Vietnamese Dong', country: 'Vietnam', flag: '🇻🇳', fallbackRate: 6325),
    (code: 'BND', symbol: r'B$', name: 'Brunei Dollar', country: 'Brunei', flag: '🇧🇳', fallbackRate: 0.313),
    (code: 'KHR', symbol: '៛', name: 'Cambodian Riel', country: 'Cambodia', flag: '🇰🇭', fallbackRate: 993),
    (code: 'LAK', symbol: '₭', name: 'Lao Kip', country: 'Laos', flag: '🇱🇦', fallbackRate: 5470),
    (code: 'MMK', symbol: 'Ks', name: 'Myanmar Kyat', country: 'Myanmar', flag: '🇲🇲', fallbackRate: 514),
    (code: 'USD', symbol: r'US$', name: 'US Dollar', country: 'United States', flag: '🇺🇸', fallbackRate: 0.245),
    (code: 'SAR', symbol: 'SAR', name: 'Saudi Riyal', country: 'Saudi Arabia', flag: '🇸🇦', fallbackRate: 0.918),
  ];

  /// Countries a trip can be created for. Timor-Leste uses the US dollar.
  static const List<Destination> destinations = [
    (countryCode: 'MY', country: 'Malaysia', currency: 'MYR'),
    (countryCode: 'SG', country: 'Singapore', currency: 'SGD'),
    (countryCode: 'ID', country: 'Indonesia', currency: 'IDR'),
    (countryCode: 'TH', country: 'Thailand', currency: 'THB'),
    (countryCode: 'PH', country: 'Philippines', currency: 'PHP'),
    (countryCode: 'VN', country: 'Vietnam', currency: 'VND'),
    (countryCode: 'BN', country: 'Brunei', currency: 'BND'),
    (countryCode: 'KH', country: 'Cambodia', currency: 'KHR'),
    (countryCode: 'LA', country: 'Laos', currency: 'LAK'),
    (countryCode: 'MM', country: 'Myanmar', currency: 'MMK'),
    (countryCode: 'TL', country: 'Timor-Leste', currency: 'USD'),
    (countryCode: 'US', country: 'United States', currency: 'USD'),
    (countryCode: 'SA', country: 'Saudi Arabia', currency: 'SAR'),
  ];

  static const Map<String, String> _countryFlags = {
    'MY': '🇲🇾',
    'SG': '🇸🇬',
    'ID': '🇮🇩',
    'TH': '🇹🇭',
    'PH': '🇵🇭',
    'VN': '🇻🇳',
    'BN': '🇧🇳',
    'KH': '🇰🇭',
    'LA': '🇱🇦',
    'MM': '🇲🇲',
    'TL': '🇹🇱',
    'US': '🇺🇸',
    'SA': '🇸🇦',
  };

  static CurrencyInfo? info(String code) {
    for (final c in currencies) {
      if (c.code == code) return c;
    }
    return null;
  }

  static List<String> get codes => [for (final c in currencies) c.code];

  static String symbolOf(String code) => info(code)?.symbol ?? code;

  static String nameOf(String code) => info(code)?.name ?? code;

  static String countryOf(String code) => info(code)?.country ?? code;

  static String flagOf(String code) => info(code)?.flag ?? '🏳';

  static String flagOfCountry(String countryCode) => _countryFlags[countryCode] ?? '🧳';

  static String countryName(String countryCode) {
    for (final d in destinations) {
      if (d.countryCode == countryCode) return d.country;
    }
    return countryCode;
  }

  /// Country code where [currency] is the main currency, e.g. "IDR" → "ID".
  static String countryCodeOf(String currency) {
    for (final d in destinations) {
      if (d.currency == currency) return d.countryCode;
    }
    return 'MY';
  }

  /// Currency used in [countryCode], or null if it is not supported.
  static String? currencyOfCountry(String countryCode) {
    for (final d in destinations) {
      if (d.countryCode == countryCode) return d.currency;
    }
    return null;
  }

  /// Units per 1 MYR for every currency, before any live update.
  static Map<String, double> get fallbackRates => {for (final c in currencies) c.code: c.fallbackRate};
}
