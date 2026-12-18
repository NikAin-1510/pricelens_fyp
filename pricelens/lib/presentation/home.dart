import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/currency_data.dart';
import '../services/app_services.dart';
import '../services/rate_history_service.dart';
import '../services/speech_service.dart';
import 'app_routes.dart';
import 'currency_picker.dart';
import 'formatters.dart';
import 'theme.dart';
import 'widgets.dart';

/// Home: two-way converter, rate graph, spending shortcut and the user's
/// chosen exchange rates.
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
                    _TrendCard(defaultCurrency: currency),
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
    final perMyr = s.rates.rateOf(currency)?.rate ?? 1;
    final myr = s.rates.convertToMYR(foreignAmount, currency);
    return PLCard(
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(shape: BoxShape.circle, gradient: Brand.fab),
              child: Icon(_typingHome ? Icons.arrow_upward : Icons.arrow_downward, size: 15, color: Colors.white),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: Caption('YOU GET · ${s.rates.flagOf(home)} $home')),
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
            '1 MYR = ${Fmt.rate(perMyr)} $currency · ${_rateAge(s)}',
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

/// Rate history over a day, a week, a month or a year. One currency shows
/// its rate; with others added through Compare, every line shows its %
/// change from the start so they can be read side by side. Tap, drag or
/// hover over the graph to read the rate at any point.
class _TrendCard extends StatefulWidget {
  /// Shown until the user picks another currency in the card.
  final String defaultCurrency;

  const _TrendCard({required this.defaultCurrency});

  @override
  State<_TrendCard> createState() => _TrendCardState();
}

class _TrendCardState extends State<_TrendCard> {
  /// Most lines that stay readable on a phone.
  static const int _maxLines = 4;

  String? _picked;
  final List<String> _compare = [];
  TrendRange _range = TrendRange.month;
  Future<List<List<RatePoint>>>? _future;
  String? _loadedKey;
  int? _loadedSlot;

  /// Chosen point across the graph, 0 (start) to 1 (now). Null shows now.
  double? _scrub;

  String get _main => _picked ?? widget.defaultCurrency;
  List<String> get _codes => [_main, ..._compare.where((c) => c != _main)];

  /// Ringgit against itself is always 1, so its own line shows what it is
  /// worth in US dollars.
  static String _quote(String code) => code == CurrencyData.home ? 'USD' : code;
  static String _label(String code) => code == CurrencyData.home ? '$code/USD' : code;

  /// Line colours that stay distinct for colour-blind readers too.
  static List<Color> _lineColors(Palette p) => [
    p.accent,
    const Color(0xFFE69F00),
    const Color(0xFF009E73),
    const Color(0xFFCC79A7),
  ];

  Future<void> _addCompare() async {
    final picked = await pickCurrency(context, selected: '', title: 'Compare with');
    if (picked == null || !mounted || _codes.contains(picked)) return;
    if (_codes.any((c) => _quote(c) == _quote(picked))) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('MYR/USD and USD are the same line, so only one is shown.')));
      return;
    }
    setState(() => _compare.add(picked));
  }

  /// "440,750" for big units such as rupiah, "23.96" for small ones.
  static String _amount(double value) => value >= 1000 ? Fmt.wholeNumber(value) : Fmt.money(value);

  /// The graph as a sum: what RM 100 bought at its start, and what it buys
  /// at the chosen point.
  Widget _explained(Palette p, List<String> codes, List<List<RatePoint>> lines, int Function(List<RatePoint>) at) {
    const ringgit = 100;
    final main = lines.first;
    final colors = _lineColors(p);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.soft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.softBorder, width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'What RM $ringgit gets you',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.text),
          ),
          Text(
            '${_pointLabel(main.first.date)} → ${_pointLabel(main[at(main)].date)}',
            style: TextStyle(fontSize: 10, color: p.textSub),
          ),
          for (var i = 0; i < codes.length; i++)
            if (lines[i].length >= 2)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _explainedRow(
                  p,
                  _quote(codes[i]),
                  colors[i % colors.length],
                  lines[i].first.perMyr * ringgit,
                  lines[i][at(lines[i])].perMyr * ringgit,
                ),
              ),
          const SizedBox(height: 8),
          Text(
            'More = your ringgit is stronger, so shopping there costs you less.',
            style: TextStyle(fontSize: 10, color: p.textSub),
          ),
        ],
      ),
    );
  }

  Widget _explainedRow(Palette p, String code, Color color, double before, double after) {
    final difference = _amount((after - before).abs());
    final same = difference == _amount(0);
    final more = after > before;
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(
                '${_amount(before)} → ${_amount(after)} $code',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.text),
              ),
              Text(
                same ? 'no change' : '$difference $code ${more ? 'more' : 'less'}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: same ? p.textSub : (more ? Brand.greenDark : Brand.red),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Changes when the graph has new points to show: every 10 minutes for
  /// a day, every day for longer ranges.
  int get _slot {
    final now = DateTime.now();
    return _range == TrendRange.day ? now.millisecondsSinceEpoch ~/ 600000 : now.day;
  }

  Future<List<List<RatePoint>>> _load(AppServices s, List<String> codes) =>
      Future.wait([for (final c in codes) s.rateHistory.series(_quote(c), _range)]);

  /// Downloads newer points while the current graph stays on screen.
  Future<void> _reload(AppServices s, List<String> codes, String key) async {
    final lines = await _load(s, codes);
    if (!mounted || key != _loadedKey) return;
    setState(() => _future = SynchronousFuture(lines));
  }

  /// Label under the graph: hours for a day, days for a week or month,
  /// month and year for a year.
  String _tick(DateTime d) => switch (_range) {
    TrendRange.day => Fmt.hhmm(d),
    TrendRange.week => Fmt.weekdayDay(d),
    TrendRange.month => Fmt.dayMonth(d),
    TrendRange.year => Fmt.monthYear(d),
  };

  /// Label of one point of the graph.
  String _pointLabel(DateTime d) {
    final today = Fmt.sameDay(d, DateTime.now());
    if (_range == TrendRange.day) return '${today ? 'Today' : Fmt.dayMonth(d)}, ${Fmt.hhmm(d)}';
    if (today) return 'Today';
    return _range == TrendRange.year ? Fmt.longDate(d) : Fmt.shortDate(d);
  }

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
    final codes = _codes;
    final key = '${codes.join(',')}|${_range.name}';
    if (key != _loadedKey) {
      _loadedKey = key;
      _scrub = null;
      _loadedSlot = _slot;
      _future = _load(s, codes);
    } else if (_loadedSlot != _slot) {
      _loadedSlot = _slot;
      _reload(s, codes, key);
    }
    final colors = _lineColors(p);

    return PLCard(
      child: FutureBuilder<List<List<RatePoint>>>(
        future: _future,
        builder: (context, snap) {
          final loading = snap.connectionState != ConnectionState.done;
          final now = DateTime.now();
          // Each line, finished with the live rate. A daily rate is only
          // added when the line's own data is older than an hour.
          final lines = [
            for (var i = 0; i < codes.length; i++)
              () {
                final past = snap.data?.elementAtOrNull(i) ?? const <RatePoint>[];
                final live = s.rates.rateOf(_quote(codes[i]))?.rate;
                final stale = past.isEmpty || now.difference(past.last.date).inMinutes > 60;
                return [...past, if (live != null && (stale || s.rates.live)) (date: now, perMyr: live)];
              }(),
          ];
          final comparing = codes.length > 1;
          final main = lines.first;
          final ready = main.length >= 2;
          final drawn = [
            for (final l in lines)
              if (l.length >= 2) l,
          ];

          // The graph runs from the earliest point of any line to now.
          final from = ready ? drawn.map((l) => l.first.date).reduce((a, b) => a.isBefore(b) ? a : b) : now;
          final to = ready ? drawn.map((l) => l.last.date).reduce((a, b) => a.isAfter(b) ? a : b) : now;
          final spanMs = math.max(1, to.difference(from).inMilliseconds);
          double xOf(DateTime d) => d.difference(from).inMilliseconds / spanMs;
          DateTime timeAt(double x) => from.add(Duration(milliseconds: (x * spanMs).round()));

          final target = _scrub == null ? to : timeAt(_scrub!);
          int at(List<RatePoint> line) => _scrub == null ? line.length - 1 : _nearest(line, target);
          double changeOf(List<RatePoint> line) =>
              line.length < 2 ? 0 : (line[at(line)].perMyr / line.first.perMyr - 1) * 100;
          final shown = ready ? main[at(main)] : null;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CurrencyButton(
                        code: _main,
                        onTap: () async {
                          final picked = await pickCurrency(context, selected: _main, title: 'Show rate for');
                          if (picked != null && mounted) {
                            setState(() {
                              _picked = picked;
                              _compare.removeWhere((c) => _quote(c) == _quote(picked));
                            });
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      Text(comparing ? '% change' : 'per 1 MYR', style: TextStyle(fontSize: 10.5, color: p.textSub)),
                    ],
                  ),
                  Row(mainAxisSize: MainAxisSize.min, children: [for (final r in TrendRange.values) _rangeChip(p, r)]),
                ],
              ),
              const SizedBox(height: 10),
              // Legend: each line's colour, its change, and ✕ to stop comparing.
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (var i = 0; i < codes.length; i++)
                    _LegendChip(
                      code: _label(codes[i]),
                      color: colors[i % colors.length],
                      change: lines[i].length >= 2 ? changeOf(lines[i]) : null,
                      onRemove: i == 0 ? null : () => setState(() => _compare.remove(codes[i])),
                    ),
                  if (codes.length < _maxLines)
                    ActionChip(
                      avatar: Icon(Icons.stacked_line_chart, size: 15, color: p.accent),
                      label: const Text('Compare'),
                      labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.accent),
                      backgroundColor: p.soft,
                      side: BorderSide(color: p.softBorder),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onPressed: _addCompare,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (shown != null && !comparing)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 8,
                  children: [
                    Text(
                      '${Fmt.rate(shown.perMyr)} ${_quote(_main)}',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.text),
                    ),
                    Text(_pointLabel(shown.date), style: TextStyle(fontSize: 11, color: p.textSub)),
                  ],
                )
              else if (shown != null)
                Text(
                  _pointLabel(shown.date),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.text),
                ),
              const SizedBox(height: 8),
              SizedBox(
                height: 150,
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
                          void scrubAt(double dx) => setState(() => _scrub = (dx / box.maxWidth).clamp(0.0, 1.0));
                          void clear() {
                            if (_scrub != null) setState(() => _scrub = null);
                          }

                          final tip = _scrub == null
                              ? null
                              : (
                                  x: xOf(main[at(main)].date),
                                  title: _pointLabel(main[at(main)].date),
                                  rows: [
                                    for (var i = 0; i < lines.length; i++)
                                      if (lines[i].length >= 2)
                                        (
                                          text: comparing
                                              ? '${_label(codes[i])}  ${Fmt.rate(lines[i][at(lines[i])].perMyr)}  '
                                                    '${changeOf(lines[i]) >= 0 ? '+' : ''}${changeOf(lines[i]).toStringAsFixed(2)}%'
                                              : '${_label(codes[i])}  ${Fmt.rate(lines[i][at(lines[i])].perMyr)}',
                                          color: colors[i % colors.length],
                                        ),
                                  ],
                                );
                          return Semantics(
                            label: comparing
                                ? 'Graph comparing ${codes.map(_label).join(', ')} over ${_range.label}'
                                : '${_label(_main)} rate graph over ${_range.label}',
                            hint: 'Tap or drag to read the rate at a point',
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
                                  child: CustomPaint(
                                    size: Size(box.maxWidth, 150),
                                    painter: _RateGraphPainter(
                                      lines: [
                                        for (var i = 0; i < lines.length; i++)
                                          if (lines[i].length >= 2)
                                            (
                                              points: [
                                                for (final pt in lines[i])
                                                  (
                                                    xOf(pt.date),
                                                    comparing
                                                        ? (pt.perMyr / lines[i].first.perMyr - 1) * 100
                                                        : pt.perMyr,
                                                  ),
                                              ],
                                              mark: at(lines[i]),
                                              color: colors[i % colors.length],
                                            ),
                                      ],
                                      percent: comparing,
                                      tip: tip,
                                      grid: p.divider,
                                      label: p.textSub,
                                      tipBackground: p.card,
                                      tipBorder: p.cardBorder,
                                      tipText: p.text,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (ready) ...[
                const SizedBox(height: 6),
                // Four evenly spaced labels along the time axis.
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final f in const [0.0, 1 / 3, 2 / 3, 1.0])
                      Text(_tick(timeAt(f)), style: TextStyle(fontSize: 9.5, color: p.textSub)),
                  ],
                ),
                const SizedBox(height: 12),
                _explained(p, codes, lines, at),
              ],
            ],
          );
        },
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

/// Line colour, currency, and its change in green ▲ or red ▼.
class _LegendChip extends StatelessWidget {
  final String code;
  final Color color;
  final double? change;
  final VoidCallback? onRemove;

  const _LegendChip({required this.code, required this.color, required this.change, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = change;
    final up = (c ?? 0) >= 0;
    return Container(
      padding: EdgeInsets.fromLTRB(10, 5, onRemove == null ? 10 : 2, 5),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: p.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(width: 6),
          Text(
            code,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.text),
          ),
          if (c != null) ...[
            const SizedBox(width: 6),
            Text(
              '${up ? '▲' : '▼'} ${c.abs().toStringAsFixed(2)}%',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: up ? Brand.greenDark : Brand.red),
            ),
          ],
          if (onRemove != null)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close, size: 14, color: p.textSub, semanticLabel: 'Stop comparing $code'),
              ),
            ),
        ],
      ),
    );
  }
}

typedef _GraphTip = ({double x, String title, List<({String text, Color color})> rows});

class _RateGraphPainter extends CustomPainter {
  /// Each line: points as (x from 0 to 1 along time, value), and the index
  /// of the point to mark.
  final List<({List<(double, double)> points, int mark, Color color})> lines;

  /// Values are % change: draws a 0% line and % labels.
  final bool percent;

  /// Box with the rates at the chosen point, or null.
  final _GraphTip? tip;
  final Color grid;
  final Color label;
  final Color tipBackground;
  final Color tipBorder;
  final Color tipText;

  _RateGraphPainter({
    required this.lines,
    required this.percent,
    required this.tip,
    required this.grid,
    required this.label,
    required this.tipBackground,
    required this.tipBorder,
    required this.tipText,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (lines.isEmpty) return;
    final values = [
      for (final l in lines)
        for (final (_, v) in l.points) v,
    ];
    var minV = values.reduce(math.min);
    var maxV = values.reduce(math.max);
    if (percent) {
      minV = math.min(minV, 0);
      maxV = math.max(maxV, 0);
    }
    final span = (maxV - minV) == 0 ? 1 : maxV - minV;
    double y(double v) => size.height * (0.9 - (v - minV) / span * 0.8);
    Offset at((double, double) pt) => Offset(pt.$1 * size.width, y(pt.$2));

    final dash = Paint()
      ..color = grid
      ..strokeWidth = 1;
    void dashed(double yPos) {
      for (double x = 0; x < size.width; x += 6) {
        canvas.drawLine(Offset(x, yPos), Offset(math.min(x + 3, size.width), yPos), dash);
      }
    }

    if (percent) {
      dashed(y(0));
      for (final v in [maxV, minV]) {
        if (v == 0) continue;
        final tp = TextPainter(
          text: TextSpan(
            text: '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)}%',
            style: TextStyle(fontSize: 9, color: label),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(size.width - tp.width, y(v) - (v > 0 ? tp.height + 2 : -2)));
      }
    } else {
      for (final f in [0.1, 0.5, 0.9]) {
        dashed(size.height * f);
      }
    }

    if (tip != null) {
      final x = tip!.x * size.width;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = label.withValues(alpha: 0.6)
          ..strokeWidth = 1.2,
      );
    }

    for (final (index, line) in lines.indexed) {
      final pts = line.points;
      final path = Path()..moveTo(at(pts.first).dx, at(pts.first).dy);
      for (final pt in pts.skip(1)) {
        path.lineTo(at(pt).dx, at(pt).dy);
      }
      // Only a single line gets the soft fill; several would muddy each other.
      if (lines.length == 1 && index == 0) {
        final area = Path.from(path)
          ..lineTo(at(pts.last).dx, size.height)
          ..lineTo(at(pts.first).dx, size.height)
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [line.color.withValues(alpha: 0.22), line.color.withValues(alpha: 0)],
            ).createShader(Offset.zero & size),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = line.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
      final pt = at(pts[line.mark.clamp(0, pts.length - 1)]);
      canvas.drawCircle(pt, 6, Paint()..color = line.color.withValues(alpha: 0.2));
      canvas.drawCircle(pt, 3.5, Paint()..color = line.color);
    }

    if (tip != null) _paintTip(canvas, size, tip!);
  }

  /// A small box beside the chosen point with its date and rates.
  void _paintTip(Canvas canvas, Size size, _GraphTip tip) {
    TextPainter text(String s, TextStyle style) => TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final title = text(tip.title, TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: label));
    final rows = [
      for (final r in tip.rows) text(r.text, TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tipText)),
    ];
    const pad = 8.0, dot = 8.0, gap = 3.0;
    final width = [title.width, for (final r in rows) r.width + dot + 6].reduce(math.max) + pad * 2;
    final height = pad * 2 + title.height + [for (final r in rows) r.height + gap].fold(0.0, (a, b) => a + b);
    final x = tip.x * size.width;
    // Sit to the right of the line, or to the left near the end.
    final left = (x + 10 + width <= size.width ? x + 10 : x - 10 - width)
        .clamp(0.0, math.max(0.0, size.width - width))
        .toDouble();
    final box = RRect.fromRectAndRadius(Rect.fromLTWH(left, 0, width, height), const Radius.circular(8));
    canvas.drawRRect(box, Paint()..color = tipBackground);
    canvas.drawRRect(
      box,
      Paint()
        ..color = tipBorder
        ..style = PaintingStyle.stroke,
    );
    var top = pad;
    title.paint(canvas, Offset(left + pad, top));
    top += title.height + gap;
    for (final (i, r) in rows.indexed) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left + pad, top + (r.height - dot) / 2, dot, dot),
          const Radius.circular(2),
        ),
        Paint()..color = tip.rows[i].color,
      );
      r.paint(canvas, Offset(left + pad + dot + 6, top));
      top += r.height + gap;
    }
  }

  @override
  bool shouldRepaint(_RateGraphPainter old) => true;
}
