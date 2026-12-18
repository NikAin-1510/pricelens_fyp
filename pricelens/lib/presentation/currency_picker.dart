import 'package:flutter/material.dart';

import '../data/currency_data.dart';
import '../services/app_services.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opens "Choose a currency" and returns the code picked, or null.
Future<String?> pickCurrency(BuildContext context, {required String selected, String title = 'Choose a currency'}) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => CurrencyPickerScreen(selected: selected, title: title),
    ),
  );
}

/// Lets the user tick which currencies are listed on Home.
Future<void> manageHomeRates(BuildContext context) {
  return Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => const CurrencyPickerScreen(title: 'Filter currencies', manage: true)));
}

/// Searchable currency list with a Popular section, like a banking app.
/// In [manage] mode each row is a tick box for the Home rates list.
class CurrencyPickerScreen extends StatefulWidget {
  final String? selected;
  final String title;
  final bool manage;

  const CurrencyPickerScreen({super.key, this.selected, required this.title, this.manage = false});

  /// Currencies Malaysian travellers use most.
  static const List<String> popular = ['SGD', 'IDR', 'THB', 'USD', 'SAR'];

  @override
  State<CurrencyPickerScreen> createState() => _CurrencyPickerScreenState();
}

class _CurrencyPickerScreenState extends State<CurrencyPickerScreen> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _matches(CurrencyInfo c, String q) =>
      c.code.toLowerCase().contains(q) || c.name.toLowerCase().contains(q) || c.country.toLowerCase().contains(q);

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return AppScaffold(
      showNav: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([_query, s.settings]),
        builder: (context, _) {
          final p = Palette.of(context);
          final q = _query.text.trim().toLowerCase();
          // The home currency (MYR) can't be a "foreign rate" on Home.
          final all = [
            for (final c in CurrencyData.currencies)
              if (!(widget.manage && c.code == CurrencyData.home)) c,
          ]..sort((a, b) => a.code.compareTo(b.code));
          final shown = s.settings.homeRates;

          final List<Widget> sections;
          if (q.isNotEmpty) {
            final results = all.where((c) => _matches(c, q)).toList();
            sections = [
              _heading(p, 'Results'),
              if (results.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No currency matches “${_query.text.trim()}”',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: p.textSub),
                  ),
                ),
              for (final c in results) _row(s, p, c),
            ];
          } else if (widget.manage) {
            sections = [
              _heading(p, 'Shown on Home · ${shown.length}'),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Tick a currency below to show its rate on Home.',
                    style: TextStyle(fontSize: 12, color: p.textSub),
                  ),
                ),
              for (final code in shown)
                if (CurrencyData.info(code) case final c?) _row(s, p, c),
              _heading(p, 'Other currencies'),
              for (final c in all)
                if (!shown.contains(c.code)) _row(s, p, c),
            ];
          } else {
            sections = [
              _heading(p, 'Popular currencies'),
              for (final code in CurrencyPickerScreen.popular)
                if (CurrencyData.info(code) case final c?) _row(s, p, c),
              _heading(p, 'All currencies'),
              for (final c in all) _row(s, p, c),
            ];
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppHeader(showBack: true),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: ScreenTitle(title: widget.title),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  controller: _query,
                  style: TextStyle(fontSize: 14, color: p.text),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search for a currency / country',
                    hintStyle: TextStyle(fontSize: 14, color: p.textSub),
                    prefixIcon: Icon(Icons.search, color: p.textSub),
                    suffixIcon: q.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: Icon(Icons.close, size: 18, color: p.textSub),
                            onPressed: _query.clear,
                          ),
                    filled: true,
                    fillColor: p.card,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(99),
                      borderSide: BorderSide(color: p.cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(99),
                      borderSide: BorderSide(color: p.accent, width: 1.5),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: sections),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _heading(Palette p, String text) => Container(
    margin: const EdgeInsets.only(top: 20),
    padding: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: p.divider)),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.textSub),
    ),
  );

  Widget _row(AppServices s, Palette p, CurrencyInfo c) {
    final on = widget.manage ? s.settings.homeRates.contains(c.code) : c.code == widget.selected;
    return Semantics(
      selected: on,
      button: true,
      child: InkWell(
        onTap: () {
          if (widget.manage) {
            s.settings.toggleHomeRate(c.code);
          } else {
            Navigator.of(context).pop(c.code);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              FlagCircle(flag: c.flag, size: 44),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.code,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text),
                    ),
                    const SizedBox(height: 2),
                    Text(c.name, style: TextStyle(fontSize: 12.5, color: p.textSub)),
                  ],
                ),
              ),
              if (widget.manage)
                Icon(on ? Icons.check_circle : Icons.add_circle_outline, color: on ? p.accent : p.textSub, size: 24)
              else if (on)
                Icon(Icons.check, color: p.accent, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

/// A flag emoji inside a round badge.
class FlagCircle extends StatelessWidget {
  final String flag;
  final double size;

  const FlagCircle({super.key, required this.flag, this.size = 28});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.input,
        border: Border.all(color: p.cardBorder),
      ),
      child: ExcludeSemantics(
        child: Text(
          flag,
          style: TextStyle(fontSize: size * 0.55, height: 1.15),
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
  }
}
