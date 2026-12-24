import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/currency_data.dart';
import '../services/app_services.dart';
import '../services/rate_history_service.dart';
import '../services/rates_service.dart';
import '../services/speech_service.dart';
import 'app_routes.dart';
import 'currency_picker.dart';
import 'formatters.dart';
import 'theme.dart';
import 'widgets.dart';

/// Home page.
///
/// * Converter: "You pay" (foreign money) and "In your money" (home
///   currency). Either box can be typed in, and the swap button switches
///   their currencies.
/// * Rate graph of the two currencies over 1D, 7D, 1M or 1Y, with the
///   freshness of the rate under it.
/// * Shortcut to the active trip's spending, and a list of exchange rates
///   the user picked.
///
/// The foreign currency follows GPS unless the user picks one by hand.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _foreign = TextEditingController(text: '45000');
  final TextEditingController _home = TextEditingController();

  /// True after the user typed in the home-currency box: the foreign box
  /// is then worked out from it instead of the other way round.
  bool _typingHome = false;

  @override
  void dispose() {
    _foreign.dispose();
    _home.dispose();
    super.dispose();
  }

  static double _parse(String text) => double.tryParse(text.replaceAll(',', '')) ?? 0;

  /// Big-unit currencies (rupiah, dong…) read better without decimals.
  static String _show(double value) => value == 0 ? '' : (value >= 1000 ? Fmt.wholeNumber(value) : Fmt.money(value));

  /// Puts the worked-out amount into the box the user is not typing in.
  void _fill(TextEditingController box, String text) {
    if (box.text == text) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && box.text != text) box.text = text;
    });
  }

  /// Swaps the currencies of the two boxes, like a money-transfer app.
  /// The amount in "In your money" moves up to "You pay". Picking the
  /// currency this way stops GPS from changing it back.
  void _swap(AppServices s, String currency, String home) {
    if (currency == home) return;
    setState(() {
      _foreign.text = _home.text;
      _typingHome = false;
    });
    s.settings.homeCurrency = currency;
    s.location.pickManually(home);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return AppScaffold(
      tab: AppRoutes.home,
      child: ListenableBuilder(
        listenable: Listenable.merge([s.rates, s.settings, s.location, s.auth, s.history, s.trips]),
        builder: (context, _) {
          final p = Palette.of(context);
          final currency = s.settings.detectedCurrency;
          final home = s.settings.homeCurrency;

          final double foreignAmount, homeAmount;
          if (_typingHome) {
            homeAmount = _parse(_home.text);
            foreignAmount = s.rates.convertFromMYR(s.rates.convertToMYR(homeAmount, home), currency);
            _fill(_foreign, _show(foreignAmount));
          } else {
            foreignAmount = _parse(_foreign.text);
            homeAmount = s.rates.convertFromMYR(s.rates.convertToMYR(foreignAmount, currency), home);
            _fill(_home, _show(homeAmount));
          }

          return Column(
            children: [
              AppHeader(trailing: CartIconButton()),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, kNavClearance),
                  children: [
                    ScreenTitle(title: 'Price scanner\n& converter', fontSize: 24),
                    const SizedBox(height: 12),
                    _statusChips(s, p, currency),
                    const SizedBox(height: 16),
                    _converterCard(s, p, currency, home, foreignAmount, homeAmount),
                    const SizedBox(height: 16),
                    _insightsShortcut(s, p),
                    const SizedBox(height: 16),
                    _ratesList(s, p, currency),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Location chip: where GPS found the user, or the currency picked by
  /// hand. Tapping it detects the location again.
  String _locationLabel(AppServices s, String currency) {
    final location = s.location;
    if (!s.settings.gps) return '${s.rates.flagOf(currency)} Manual: ${s.rates.countryOf(currency)} · $currency';
    if (location.detecting) return 'Finding your location…';
    final country = location.country;
    if (country == null) return 'GPS off · ${s.rates.flagOf(currency)} $currency · tap to retry';
    final place = '${CurrencyData.flagOfCountry(country)} ${CurrencyData.countryName(country)}';
    return location.atHome ? 'GPS: $place (home) · $currency' : 'GPS: $place · $currency';
  }

  Widget _statusChips(AppServices s, Palette p, String currency) {
    final online = s.rates.online;
    final onlineBg = online ? (p.isDark ? Brand.green.withValues(alpha: 0.1) : const Color(0xFFF1E9FC)) : p.dangerSoft;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        Semantics(
          button: true,
          hint: 'Detect currency from location',
          child: GestureDetector(
            onTap: () {
              if (!s.settings.gps) {
                s.settings.gps = true; // Turning GPS back on starts a detection.
              } else {
                s.location.detect();
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: p.isDark ? Brand.cyan.withValues(alpha: 0.12) : const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: p.softBorder, width: 0.6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(s.settings.gps ? Icons.my_location : Icons.location_on_outlined, size: 12, color: p.accent),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      _locationLabel(s, currency),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: p.accent),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: onlineBg, borderRadius: BorderRadius.circular(99)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(online ? Icons.wifi : Icons.wifi_off, size: 11, color: online ? Brand.purple : Brand.red),
              const SizedBox(width: 4),
              Text(
                s.rates.refreshing
                    ? 'Updating rates…'
                    : (s.rates.live ? 'Live' : (online ? 'Daily rates' : 'Offline · cached')),
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w500, color: online ? Brand.purple : Brand.red),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _converterCard(
    AppServices s,
    Palette p,
    String currency,
    String home,
    double foreignAmount,
    double homeAmount,
  ) {
    final myr = s.rates.convertToMYR(foreignAmount, currency);
    // At home both boxes are the same currency, so the graph shows the US dollar.
    final quote = currency == home ? (home == 'USD' ? 'MYR' : 'USD') : home;

    return PLCard(
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RateChart(base: currency, quote: quote),
          const SizedBox(height: 14),
          Caption('YOU PAY · ${s.rates.flagOf(currency)} $currency'),
          const SizedBox(height: 6),
          _amountBox(
            s,
            p,
            controller: _foreign,
            code: currency,
            active: !_typingHome,
            onTyped: () => setState(() => _typingHome = false),
            onPick: () async {
              final picked = await pickCurrency(context, selected: currency);
              if (picked != null) s.location.pickManually(picked);
            },
          ),
          // The swap button sits right between the two boxes, beside the caption.
          Stack(
            alignment: Alignment.center,
            children: [
              Row(
                children: [
                  Expanded(child: Caption('IN YOUR MONEY · ${s.rates.flagOf(home)} $home')),
                  IconButton(
                    tooltip: 'Read aloud',
                    visualDensity: VisualDensity.compact,
                    onPressed: myr > 0
                        ? () => s.speech.speak(
                            SpeechService.phrase(
                              amount: _show(foreignAmount),
                              currencyName: s.rates.nameOf(currency),
                              myr: myr,
                            ),
                          )
                        : null,
                    icon: Icon(Icons.volume_up_outlined, size: 20, color: myr > 0 ? p.accent : p.textSub),
                  ),
                ],
              ),
              Tooltip(
                message: 'Swap currencies',
                child: Semantics(
                  button: true,
                  label: 'Swap $currency and $home',
                  child: Material(
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: Ink(
                      decoration: BoxDecoration(shape: BoxShape.circle, gradient: Brand.fab),
                      child: InkWell(
                        onTap: () => _swap(s, currency, home),
                        child: const SizedBox(
                          width: 36,
                          height: 36,
                          child: Icon(Icons.swap_vert, size: 20, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          _amountBox(
            s,
            p,
            controller: _home,
            code: home,
            active: _typingHome,
            highlight: true,
            onTyped: () => setState(() => _typingHome = true),
            onPick: () async {
              final picked = await pickCurrency(context, selected: home, title: 'Your home currency');
              if (picked != null) s.settings.homeCurrency = picked;
            },
          ),
          const SizedBox(height: 10),
          Text(
            'Rates by ${s.rates.source ?? 'built-in table'} · ${_rateAge(s)}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: p.textSub),
          ),
        ],
      ),
    );
  }

  /// An amount box with its currency button, like a money-transfer app.
  /// Both boxes can be typed in; the other one follows.
  Widget _amountBox(
    AppServices s,
    Palette p, {
    required TextEditingController controller,
    required String code,
    required bool active,
    required VoidCallback onTyped,
    required VoidCallback onPick,
    bool highlight = false,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
      decoration: BoxDecoration(
        color: highlight ? p.soft : p.input,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: active ? p.accent : (highlight ? p.softBorder : p.cardBorder),
          width: active ? 1.4 : 1,
        ),
      ),
      child: Row(
        children: [
          Text(
            s.rates.symbolOf(code),
            style: TextStyle(fontSize: 16, color: p.textSub, fontWeight: FontWeight.w500),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              onChanged: (_) => onTyped(),
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: highlight ? p.accent : p.text),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '0',
                hintStyle: TextStyle(color: p.textSub),
              ),
            ),
          ),
          _CurrencyButton(code: code, onTap: onPick),
        ],
      ),
    );
  }

  /// How fresh the rates in use are, e.g. "updated Today 08:00".
  String _rateAge(AppServices s) {
    final updated = s.rates.updatedAt;
    if (updated == null) return 'built-in rate';
    return 'updated ${Fmt.timeAgo(updated)}${s.rates.online ? '' : ' · offline'}';
  }

  Widget _insightsShortcut(AppServices s, Palette p) {
    final String subtitle;
    if (s.auth.isGuest) {
      subtitle = 'Log in to track your spending';
    } else if (s.history.records.isEmpty) {
      subtitle = 'Scan to start tracking';
    } else {
      final trip = s.trips.activeTrip;
      subtitle = '${Fmt.rm(s.history.spentOn(trip.id))} of RM ${Fmt.wholeNumber(trip.budget)} · ${trip.name}';
    }
    return PLCard(
      onTap: () => AppRoutes.go(context, AppRoutes.insights),
      child: Row(
        children: [
          TintedIcon(
            icon: Icons.pie_chart_outline,
            color: p.isDark ? p.accent : Brand.cyan,
            background: p.soft,
            size: 40,
            radius: 12,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Spending insights',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(fontSize: 10, color: p.textSub)),
              ],
            ),
          ),
          Icon(Icons.chevron_right, size: 18, color: p.textSub),
        ],
      ),
    );
  }

  Widget _ratesList(AppServices s, Palette p, String currency) {
    final rates = [for (final code in s.settings.homeRates) ?s.rates.rateOf(code)];
    return PLCard(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(child: Caption('EXCHANGE RATES · PER MYR')),
              Text('${rates.length} shown', style: TextStyle(fontSize: 10, color: p.textSub)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Semantics(
                  button: true,
                  label: 'Filter currencies',
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => manageHomeRates(context),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: p.cardBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.filter_list, size: 16, color: p.accent),
                          const SizedBox(width: 6),
                          Text(
                            'Filter',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.text),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (rates.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 10, 12),
              child: Text(
                'No currencies chosen. Tap Filter to pick the ones you want to follow.',
                style: TextStyle(fontSize: 11, color: p.textSub),
              ),
            ),
          for (var i = 0; i < rates.length; i++)
            InkWell(
              onTap: () => s.location.pickManually(rates[i].currency),
              child: Container(
                padding: const EdgeInsets.fromLTRB(0, 9, 10, 9),
                decoration: BoxDecoration(
                  border: i < rates.length - 1 ? Border(bottom: BorderSide(color: p.divider, width: 0.6)) : null,
                ),
                child: Row(
                  children: [
                    FlagCircle(flag: rates[i].flag, size: 32),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rates[i].currency,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: rates[i].currency == currency ? p.accent : p.text,
                              fontWeight: rates[i].currency == currency ? FontWeight.w700 : FontWeight.w600,
                            ),
                          ),
                          Text(rates[i].name, style: TextStyle(fontSize: 9.5, color: p.textSub)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Fmt.rate(rates[i].rate),
                          style: TextStyle(fontSize: 11.5, color: p.accent, fontWeight: FontWeight.w600),
                        ),
                        if (rates[i].currency == currency)
                          Text('converting', style: TextStyle(fontSize: 8.5, color: p.textSub)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
          if (s.rates.source != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Rates by ${s.rates.source} · updated ${Fmt.timeAgo(s.rates.updatedAt ?? DateTime.now())}',
                style: TextStyle(fontSize: 9, color: p.textSub),
              ),
            ),
        ],
      ),
    );
  }
}

/// Flag, code and a down arrow; opens "Choose a currency".
class _CurrencyButton extends StatelessWidget {
  final String code;
  final VoidCallback onTap;

  const _CurrencyButton({required this.code, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      label: 'Currency $code, change',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: p.cardBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FlagCircle(flag: CurrencyData.flagOf(code), size: 24),
              const SizedBox(width: 6),
              Text(
                code,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.text),
              ),
              Icon(Icons.keyboard_arrow_down, size: 18, color: p.textSub),
            ],
          ),
        ),
      ),
    );
  }
}

/// How much 1 [base] buys in [quote] over a day, a week, a month or a
/// year, like a money-transfer app. Tap, drag or hover over the graph to
/// read the rate on any day; the part after that day fades out.
class _RateChart extends StatefulWidget {
  final String base;
  final String quote;

  const _RateChart({required this.base, required this.quote});

  @override
  State<_RateChart> createState() => _RateChartState();
}

class _RateChartState extends State<_RateChart> {
  static const double _height = 130;

  /// Room on the right for the rate labels.
  static const double _axisWidth = 48;

  /// Room under the graph for the dates, and how many are shown.
  static const double _xAxisHeight = 18;
  static const int _xTicks = 4;

  static const double _tipWidth = 150;
  static const double _tipHeight = 40;

  TrendRange _range = TrendRange.month;
  Future<List<RatePoint>>? _future;
  String? _loadedKey;
  int? _loadedSlot;

  /// Chosen point across the graph, 0 (start) to 1 (now). Null when the
  /// user is not pointing at the graph.
  double? _scrub;

  /// "15.5972" for small rates, "3,525.10" for big ones.
  static String _rate(double value) => value >= 100 ? Fmt.money(value) : value.toStringAsFixed(4);

  /// "RM1", "Rp1,000", "SAR 1".
  static String _money(String code, double amount) {
    final symbol = CurrencyData.symbolOf(code);
    final gap = symbol.length >= 3 && RegExp(r'[A-Za-z]$').hasMatch(symbol) ? ' ' : '';
    return '$symbol$gap${amount == amount.roundToDouble() ? Fmt.wholeNumber(amount) : _rate(amount)}';
  }

  /// How many of a currency to show the rate for, so it never reads 0.0002:
  /// RM1 = Rp4,434, but Rp1,000 = RM0.2255.
  static double _unitFor(double rate) {
    var unit = 1.0;
    while (rate * unit < 0.1 && unit < 1e6) {
      unit *= 10;
    }
    return unit;
  }

  /// Changes when the graph has new points to show: every 10 minutes for
  /// a day, every day for longer ranges.
  int get _slot {
    final now = DateTime.now();
    return _range == TrendRange.day ? now.millisecondsSinceEpoch ~/ 600000 : now.day;
  }

  /// The rate of [quote] per 1 [base], built from both currencies' rates
  /// per ringgit.
  Future<List<RatePoint>> _load(AppServices s) async {
    Future<List<RatePoint>?> perMyr(String code) async =>
        code == CurrencyData.home ? null : s.rateHistory.series(code, _range);
    final both = await Future.wait([perMyr(widget.base), perMyr(widget.quote)]);
    final b = both[0], q = both[1];
    if (b == null) return q ?? const [];
    if (q == null) return [for (final pt in b) (date: pt.date, perMyr: 1 / pt.perMyr)];
    final byDate = {for (final pt in b) pt.date: pt.perMyr};
    return [
      for (final pt in q)
        if (byDate[pt.date] != null) (date: pt.date, perMyr: pt.perMyr / byDate[pt.date]!),
    ];
  }

  /// Downloads newer points while the current graph stays on screen.
  Future<void> _reload(AppServices s, String key) async {
    final line = await _load(s);
    if (!mounted || key != _loadedKey) return;
    setState(() => _future = SynchronousFuture(line));
  }

  /// Label of one point of the graph.
  String _pointLabel(DateTime d) {
    final today = Fmt.sameDay(d, DateTime.now());
    if (_range == TrendRange.day) return '${today ? 'Today' : Fmt.dayMonth(d)}, ${Fmt.hhmm(d)}';
    if (today) return 'Today';
    return _range == TrendRange.year ? Fmt.longDate(d) : Fmt.shortDate(d);
  }

  /// Label along the bottom of the graph: the time for 1D, the day for
  /// 7D, the date for 1M and the month and year for 1Y.
  String _axisLabel(DateTime d) => switch (_range) {
    TrendRange.day => Fmt.hhmm(d),
    TrendRange.week => Fmt.weekdayDay(d),
    TrendRange.month => Fmt.dayMonth(d),
    TrendRange.year => Fmt.monthYear(d),
  };

  /// The bubble over the point the user is on: when (x) and the rate (y).
  Widget _tooltip(Palette p, String when, String rate) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: p.card,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: p.cardBorder),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8, offset: const Offset(0, 2))],
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(when, style: TextStyle(fontSize: 10, color: p.textSub)),
          Text(
            rate,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.text),
          ),
        ],
      ),
    ),
  );

  /// Index of the point of [line] closest to [t].
  static int _nearest(List<RatePoint> line, DateTime t) {
    var best = 0;
    for (var i = 1; i < line.length; i++) {
      if ((line[i].date.difference(t)).abs() < (line[best].date.difference(t)).abs()) best = i;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final p = Palette.of(context);
    final base = widget.base, quote = widget.quote;
    final key = '$base|$quote|${_range.name}';
    if (key != _loadedKey) {
      _loadedKey = key;
      _scrub = null;
      _loadedSlot = _slot;
      _future = _load(s);
    } else if (_loadedSlot != _slot) {
      _loadedSlot = _slot;
      _reload(s, key);
    }

    return FutureBuilder<List<RatePoint>>(
      future: _future,
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final now = DateTime.now();
        final live = s.rates.convertFromMYR(1, quote) / s.rates.convertFromMYR(1, base);
        // The line, finished with the live rate. A daily line only gets it
        // when its own data is older than an hour.
        final past = snap.data ?? const <RatePoint>[];
        final stale = past.isEmpty || now.difference(past.last.date).inMinutes > 60;
        final line = [...past, if (stale || s.rates.live) (date: now, perMyr: live)];
        final ready = line.length >= 2;

        final from = ready ? line.first.date : now;
        final spanMs = math.max(1, now.difference(from).inMilliseconds);
        double xOf(DateTime d) => d.difference(from).inMilliseconds / spanMs;
        final scrub = ready ? _scrub : null;
        final mark = scrub == null
            ? line.length - 1
            : _nearest(line, from.add(Duration(milliseconds: (scrub * spanMs).round())));
        final unit = _unitFor(live);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [for (final r in TrendRange.values) _rangeChip(p, r)],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: _height + _xAxisHeight,
              child: !ready
                  ? Center(
                      child: loading
                          ? SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
                            )
                          : Text(
                              'Connect to the internet to see how the rate has moved.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11, color: p.textSub),
                            ),
                    )
                  : LayoutBuilder(
                      builder: (context, box) {
                        final graphWidth = box.maxWidth - _axisWidth;
                        void scrubAt(double dx) => setState(() => _scrub = (dx / graphWidth).clamp(0.0, 1.0));
                        void clear() {
                          if (_scrub != null) setState(() => _scrub = null);
                        }

                        final values = [for (final pt in line) pt.perMyr * unit];
                        final minV = values.reduce(math.min), maxV = values.reduce(math.max);
                        final point = line[mark];
                        final dotX = xOf(point.date) * graphWidth;
                        final dotY = _RateChartPainter.yFor(point.perMyr * unit, minV, maxV, _height);

                        return Semantics(
                          label:
                              '${Fmt.wholeNumber(unit)} $base in $quote over ${_range.label}. '
                              'Now ${_rate(live * unit)}, at the start ${_rate(line.first.perMyr * unit)}.',
                          hint: 'Tap or drag to read the rate on a day',
                          child: TapRegion(
                            onTapOutside: (_) => clear(),
                            child: MouseRegion(
                              onHover: (e) => scrubAt(e.localPosition.dx),
                              onExit: (_) => clear(),
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onHorizontalDragStart: (d) => scrubAt(d.localPosition.dx),
                                onHorizontalDragUpdate: (d) => scrubAt(d.localPosition.dx),
                                onTapDown: (d) => scrubAt(d.localPosition.dx),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    CustomPaint(
                                      size: Size(box.maxWidth, _height),
                                      painter: _RateChartPainter(
                                        points: [for (var i = 0; i < line.length; i++) (xOf(line[i].date), values[i])],
                                        minV: minV,
                                        maxV: maxV,
                                        mark: mark,
                                        scrubbing: scrub != null,
                                        axisWidth: _axisWidth,
                                        format: _rate,
                                        color: p.accent,
                                        faded: p.textSub.withValues(alpha: 0.45),
                                        grid: p.divider,
                                        label: p.textSub,
                                      ),
                                    ),
                                    // Dates (or times for 1D) along the bottom; the end ones stay inside.
                                    Positioned(
                                      left: 0,
                                      width: graphWidth,
                                      top: _height + 4,
                                      child: Stack(
                                        children: [
                                          for (var i = 0; i < _xTicks; i++)
                                            Align(
                                              alignment: Alignment(i / (_xTicks - 1) * 2 - 1, 0),
                                              child: Text(
                                                _axisLabel(
                                                  from.add(Duration(milliseconds: spanMs * i ~/ (_xTicks - 1))),
                                                ),
                                                style: TextStyle(fontSize: 10, color: p.textSub),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    // The point's date and rate, right above (or below) it.
                                    if (scrub != null)
                                      Positioned(
                                        left: (dotX - _tipWidth / 2).clamp(
                                          0.0,
                                          math.max(0.0, box.maxWidth - _tipWidth),
                                        ),
                                        top: dotY > _tipHeight + 12 ? dotY - _tipHeight - 12 : dotY + 12,
                                        width: _tipWidth,
                                        height: _tipHeight,
                                        child: IgnorePointer(
                                          child: _tooltip(
                                            p,
                                            _pointLabel(point.date),
                                            '${_money(base, unit)} = ${_money(quote, point.perMyr * unit)}',
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 6),
            _rateStatus(s, p),
            const SizedBox(height: 12),
            _rateLine(p, base, quote, live),
          ],
        );
      },
    );
  }

  /// "● Bank Negara rate · 24 Dec 12:00" with the update schedule behind the info icon.
  Widget _rateStatus(AppServices s, Palette p) {
    final rates = s.rates;
    final at = rates.updatedAt;
    final bnm = (rates.source ?? '').contains('OpenDOSM');
    final minutes = RatesService.refreshInterval.inMinutes;
    final label = !rates.live
        ? 'Offline · saved rate${at == null ? '' : ' from ${Fmt.dayMonth(at)} ${Fmt.hhmm(at)}'}'
        : '${bnm ? 'Bank Negara rate' : 'Live rate'}${at == null ? '' : ' · ${Fmt.dayMonth(at)} ${Fmt.hhmm(at)}'}';
    final schedule = bnm
        ? 'Bank Negara publishes new rates at 9 am, 12 pm and 5 pm on working days. '
              'PriceLens checks for them every $minutes minutes.'
        : 'PriceLens checks for a new rate every $minutes minutes.';
    return Center(
      child: Tooltip(
        message: schedule,
        triggerMode: TooltipTriggerMode.tap,
        showDuration: const Duration(seconds: 5),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: p.soft,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.softBorder, width: 0.6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: rates.live ? Brand.green : p.textSub, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: p.textSub),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.info_outline, size: 12, color: p.textSub),
            ],
          ),
        ),
      ),
    );
  }

  /// Both ways at once, e.g. "RM1 = S$0.3130 | S$1 = RM3.1950".
  Widget _rateLine(Palette p, String base, String quote, double live) {
    final there = _unitFor(live), back = _unitFor(1 / live);
    final strong = TextStyle(fontWeight: FontWeight.w800, color: p.text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: p.soft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.softBorder, width: 0.6),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            style: const TextStyle(fontSize: 17),
            children: [
              TextSpan(text: '${_money(base, there)} = ${_money(quote, live * there)}', style: strong),
              TextSpan(
                text: '  |  ',
                style: TextStyle(color: p.textSub, fontWeight: FontWeight.w300),
              ),
              TextSpan(text: '${_money(quote, back)} = ${_money(base, back / live)}', style: strong),
            ],
          ),
          semanticsLabel:
              '${Fmt.wholeNumber(there)} $base is ${_rate(live * there)} $quote, '
              'and ${Fmt.wholeNumber(back)} $quote is ${_rate(back / live)} $base',
        ),
      ),
    );
  }

  Widget _rangeChip(Palette p, TrendRange r) {
    final on = r == _range;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: ChoiceChip(
        label: Text(r.label),
        selected: on,
        onSelected: (_) => setState(() => _range = r),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: on ? Colors.white : p.textSub),
        selectedColor: p.accent,
        backgroundColor: p.input,
        side: BorderSide(color: on ? p.accent : p.cardBorder),
        showCheckmark: false,
      ),
    );
  }
}

class _RateChartPainter extends CustomPainter {
  /// Points as (x from 0 to 1 along time, rate), and the point the user is
  /// on. While the user is scrubbing, the line fades out after that point.
  final List<(double, double)> points;
  final double minV;
  final double maxV;
  final int mark;
  final bool scrubbing;
  final double axisWidth;
  final String Function(double) format;
  final Color color;
  final Color faded;
  final Color grid;
  final Color label;

  _RateChartPainter({
    required this.points,
    required this.minV,
    required this.maxV,
    required this.mark,
    required this.scrubbing,
    required this.axisWidth,
    required this.format,
    required this.color,
    required this.faded,
    required this.grid,
    required this.label,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final width = size.width - axisWidth;
    double y(double v) => yFor(v, minV, maxV, size.height);
    Offset at((double, double) pt) => Offset(pt.$1 * width, y(pt.$2));

    // Dashed guides at the highest, middle and lowest rate, labelled on the right.
    final dash = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final v in [maxV, (maxV + minV) / 2, minV]) {
      final yPos = y(v);
      for (double x = 0; x < width; x += 6) {
        canvas.drawLine(Offset(x, yPos), Offset(math.min(x + 3, width), yPos), dash);
      }
      final tp = TextPainter(
        text: TextSpan(
          text: format(v),
          style: TextStyle(fontSize: 9.5, color: label),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(width + 6, yPos - tp.height / 2));
    }

    Path pathOf(Iterable<(double, double)> pts) {
      final list = pts.toList();
      final path = Path()..moveTo(at(list.first).dx, at(list.first).dy);
      for (final pt in list.skip(1)) {
        path.lineTo(at(pt).dx, at(pt).dy);
      }
      return path;
    }

    final split = mark.clamp(0, points.length - 1);
    final dot = at(points[split]);
    if (scrubbing) {
      for (double yPos = 0; yPos < size.height; yPos += 6) {
        canvas.drawLine(Offset(dot.dx, yPos), Offset(dot.dx, math.min(yPos + 3, size.height)), dash);
      }
    }
    final solid = pathOf(points.take(split + 1));
    final area = Path.from(solid)
      ..lineTo(dot.dx, size.height)
      ..lineTo(at(points.first).dx, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.2), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round;
    if (split < points.length - 1) canvas.drawPath(pathOf(points.skip(split)), stroke..color = faded);
    canvas.drawPath(solid, stroke..color = color);
    canvas.drawCircle(dot, 7, Paint()..color = color.withValues(alpha: 0.2));
    canvas.drawCircle(dot, 4, Paint()..color = color);
  }

  /// Height of [v] on a graph [height] tall, with room above and below.
  static double yFor(double v, double minV, double maxV, double height) {
    final span = maxV - minV == 0 ? 1.0 : maxV - minV;
    return height * (0.9 - (v - minV) / span * 0.8);
  }

  @override
  bool shouldRepaint(_RateChartPainter old) => true;
}
