import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/history_record.dart';
import '../models/trip.dart';
import '../services/app_services.dart';
import '../services/trip_service.dart';
import 'app_routes.dart';
import 'formatters.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Range {
  all('All time'),
  day('Today'),
  week('This week'),
  month('This month');

  final String label;

  const _Range(this.label);

  /// Start of the calendar period: midnight today, Monday of this week or
  /// the 1st of this month. Null for all time.
  DateTime? get start {
    final now = DateTime.now();
    return switch (this) {
      all => null,
      day => DateTime(now.year, now.month, now.day),
      week => DateTime(now.year, now.month, now.day - (now.weekday - 1)),
      month => DateTime(now.year, now.month),
    };
  }
}

/// One bar of the spending chart: the purchases from [start] up to [end].
typedef _Bar = ({DateTime start, DateTime end, String label, String sub, String name});

enum _Segment { used, left }

/// Insights page: spending per trip.
///
/// Shows the trip's budget left, used vs left, a spending chart for the
/// chosen period, spending by shop, and the list of purchases. Users can
/// create, switch and edit trips here and add cash expenses by hand.
///
/// Only purchases (cart checkouts and manual expenses) take money from the
/// budget; price checks don't. Guests see a lock card instead.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  _Range _range = _Range.all;
  DateTime? _pickedDate;
  _Segment? _donutSel;
  int? _daySel;

  final TextEditingController _budget = TextEditingController();
  final FocusNode _budgetFocus = FocusNode();

  @override
  void dispose() {
    _budget.dispose();
    _budgetFocus.dispose();
    super.dispose();
  }

  bool _inRange(DateTime t) {
    if (_pickedDate != null) return Fmt.sameDay(t, _pickedDate!);
    final start = _range.start;
    return start == null || !t.isBefore(start);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return AppScaffold(
      tab: AppRoutes.insights,
      child: ListenableBuilder(
        listenable: Listenable.merge([s.auth, s.history, s.trips, s.rates]),
        builder: (context, _) {
          final p = Palette.of(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppHeader(trailing: CartIconButton()),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: ScreenTitle(title: 'Spending insights'),
              ),
              Expanded(
                child: s.auth.isGuest
                    ? const Padding(
                        padding: EdgeInsets.fromLTRB(32, 0, 32, kNavClearance),
                        child: Center(
                          child: GuestLock(
                            title: 'Insights need an account',
                            message:
                                'Trips and budgets are saved to your account. '
                                'Log in so PriceLens can track each trip.',
                          ),
                        ),
                      )
                    : _content(s, p),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _content(AppServices s, Palette p) {
    final trip = s.trips.activeTrip;
    final allPurchases = s.history.purchasesOf(trip.id);
    final purchases = allPurchases.where((r) => _inRange(r.timestamp)).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final spent = allPurchases.fold(0.0, (sum, r) => sum + r.toMYR);

    // Keep the budget field in sync unless the user is typing in it.
    final budgetText = trip.budget.round().toString();
    if (!_budgetFocus.hasFocus && _budget.text != budgetText) _budget.text = budgetText;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, kNavClearance),
      children: [
        _tripSelector(s, p, trip),
        const SizedBox(height: 12),
        _rangeFilter(p),
        if (_pickedDate != null) ...[const SizedBox(height: 8), _dateBanner(p, _pickedDate!, purchases)],
        const SizedBox(height: 12),
        _hero(s, trip, spent),
        const SizedBox(height: 12),
        _budgetStepper(s, p, trip),
        const SizedBox(height: 12),
        _BudgetDonut(
          spent: spent,
          budget: trip.budget,
          selected: _donutSel,
          onSelect: (seg) => setState(() => _donutSel = _donutSel == seg ? null : seg),
          foreign: trip.currency == 'MYR'
              ? null
              : (rm) =>
                    '≈ ${s.rates.symbolOf(trip.currency)} ${Fmt.wholeNumber(s.rates.convertFromMYR(rm, trip.currency))}',
        ),
        const SizedBox(height: 12),
        // Each bar picks its own purchases, so the chart gets them all.
        _spendingBars(p, allPurchases),
        const SizedBox(height: 12),
        ..._byShop(p, _sumBy(purchases, (r) => r.shop ?? 'Other')),
        _spendingHistory(s, p, trip, purchases),
        const SizedBox(height: 12),
        Text(
          'Cart checkouts and manual expenses deduct the budget · price checks don’t',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 9, color: p.textSub),
        ),
      ],
    );
  }

  List<MapEntry<String, double>> _sumBy(List<HistoryRecord> records, String Function(HistoryRecord) key) {
    final totals = <String, double>{};
    for (final r in records) {
      totals.update(key(r), (v) => v + r.toMYR, ifAbsent: () => r.toMYR);
    }
    return totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  // ───────────── Trip selector & filters ─────────────

  Widget _tripSelector(AppServices s, Palette p, Trip trip) {
    return Row(
      children: [
        Expanded(
          child: Material(
            color: p.card,
            shape: StadiumBorder(side: BorderSide(color: p.cardBorder)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => showPLSheet<void>(context, draggable: true, builder: (_) => const _TripPickerSheet()),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                child: Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 16, color: p.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${s.trips.flagOf(trip)} ${trip.name}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
                      ),
                    ),
                    Text(Fmt.plural(s.trips.trips.length, 'trip'), style: TextStyle(fontSize: 10, color: p.textSub)),
                    const SizedBox(width: 6),
                    Text('▼', style: TextStyle(fontSize: 9, color: p.textSub)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _roundButton(
          p,
          onTap: () => showPLSheet<void>(context, builder: (_) => const _TripFormSheet()),
          background: p.soft,
          border: p.accent,
          child: Icon(Icons.add, color: p.accent, size: 22),
        ),
      ],
    );
  }

  Widget _roundButton(
    Palette p, {
    required VoidCallback onTap,
    required Color background,
    required Color border,
    required Widget child,
  }) {
    return Material(
      color: background,
      shape: CircleBorder(side: BorderSide(color: border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Center(child: child)),
      ),
    );
  }

  Widget _rangeFilter(Palette p) {
    final picked = _pickedDate;
    return Row(
      children: [
        Expanded(
          child: PLDropdown<_Range>(
            value: picked != null ? _Range.all : _range,
            expand: true,
            background: p.card,
            borderColor: p.cardBorder,
            arrowColor: p.textSub,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: picked != null ? p.textSub : p.text),
            options: [for (final r in _Range.values) (r, r.label)],
            onChanged: (r) => setState(() {
              _range = r;
              _pickedDate = null;
              _daySel = null;
            }),
          ),
        ),
        const SizedBox(width: 8),
        _roundButton(
          p,
          onTap: _pickDate,
          background: picked != null ? p.accent : p.card,
          border: picked != null ? p.accent : p.cardBorder,
          child: Icon(Icons.calendar_month_outlined, size: 18, color: picked != null ? Colors.white : p.accent),
        ),
      ],
    );
  }

  /// Shows which date the insights are filtered to, with its total.
  Widget _dateBanner(Palette p, DateTime date, List<HistoryRecord> purchases) {
    final total = purchases.fold(0.0, (sum, r) => sum + r.toMYR);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: p.soft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.accent),
      ),
      child: Row(
        children: [
          Icon(Icons.event, size: 18, color: p.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Showing ${Fmt.longDate(date)}',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.text),
                ),
                Text(
                  purchases.isEmpty
                      ? 'No purchases on this day'
                      : '${Fmt.rm(total)} spent · ${Fmt.plural(purchases.length, 'purchase')}',
                  style: TextStyle(fontSize: 11, color: p.textSub),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Clear date',
            icon: Icon(Icons.close, size: 18, color: p.accent),
            onPressed: () => setState(() {
              _pickedDate = null;
              _daySel = null;
            }),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _pickedDate ?? now,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
    );
    if (date != null && mounted) {
      setState(() {
        _pickedDate = date;
        _daySel = null;
      });
    }
  }

  // ───────────── Budget ─────────────

  Widget _hero(AppServices s, Trip trip, double spent) {
    final remaining = trip.budget - spent;
    final over = spent > trip.budget;
    const white = Colors.white;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: over ? Brand.overBudget : Brand.button,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'Edit trip ${trip.name}',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => showPLSheet<void>(context, builder: (_) => _TripFormSheet(trip: trip)),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${s.trips.flagOf(trip)} ${trip.name}',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: white.withValues(alpha: 0.92),
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.edit_outlined, size: 11, color: white),
                              SizedBox(width: 3),
                              Text(
                                'Edit',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: white),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Text(
                trip.isActive ? 'ACTIVE' : 'PAST TRIP',
                style: TextStyle(fontSize: 10, color: white.withValues(alpha: 0.75)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            over ? 'OVER BUDGET' : 'BUDGET REMAINING',
            style: TextStyle(fontSize: 10, color: white.withValues(alpha: 0.8), letterSpacing: 0.5),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              // Over budget reads as a minus amount, e.g. "-RM 400.00".
              over ? '-${Fmt.rm(-remaining)}' : Fmt.rm(remaining),
              style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w800, color: white, height: 1.05),
            ),
          ),
        ],
      ),
    );
  }

  Widget _budgetStepper(AppServices s, Palette p, Trip trip) {
    void setBudget(double value) {
      _budgetFocus.unfocus();
      s.trips.setBudget(trip.id, value);
    }

    return PLCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trip budget',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
                ),
                Text(
                  trip.currency != 'MYR'
                      ? '≈ ${s.rates.symbolOf(trip.currency)} ${Fmt.wholeNumber(s.rates.convertFromMYR(trip.budget, trip.currency))}'
                      : 'Set the envelope for this trip',
                  style: TextStyle(fontSize: 10, color: p.textSub),
                ),
              ],
            ),
          ),
          StepButton(symbol: '−', onTap: () => setBudget(math.max(50, trip.budget - 50))),
          const SizedBox(width: 8),
          Text(
            'RM',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.textSub),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 64,
            child: TextField(
              controller: _budget,
              focusNode: _budgetFocus,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.accent),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: p.soft,
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: p.cardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: p.accent),
                ),
              ),
              onChanged: (v) => s.trips.setBudget(trip.id, double.tryParse(v) ?? 0),
              onTapOutside: (_) => _budgetFocus.unfocus(),
            ),
          ),
          const SizedBox(width: 8),
          StepButton(symbol: '+', onTap: () => setBudget(trip.budget + 50)),
        ],
      ),
    );
  }

  // ───────────── Charts & lists ─────────────

  /// The bars for the chosen filter: 4-hour blocks for today, Monday to
  /// Sunday for this week, 7-day blocks for this month, and the 7 days up to
  /// the picked date (or the latest purchase) otherwise.
  List<_Bar> _bars(List<HistoryRecord> purchases) {
    _Bar day(DateTime d) => (
      start: d,
      end: DateTime(d.year, d.month, d.day + 1),
      label: Fmt.weekday(d)[0],
      sub: '${d.day}',
      name: Fmt.shortDate(d),
    );

    final start = _range.start;
    if (_pickedDate == null && start != null) {
      switch (_range) {
        case _Range.day:
          return [
            for (var h = 0; h < 24; h += 4)
              (
                start: DateTime(start.year, start.month, start.day, h),
                end: DateTime(start.year, start.month, start.day, h + 4),
                label: '${h.toString().padLeft(2, '0')}:00',
                sub: '',
                name: '${h.toString().padLeft(2, '0')}:00 – ${(h + 4).toString().padLeft(2, '0')}:00',
              ),
          ];
        case _Range.week:
          return [for (var i = 0; i < 7; i++) day(DateTime(start.year, start.month, start.day + i))];
        case _Range.month:
          final lastDay = DateTime(start.year, start.month + 1, 0).day;
          return [
            for (var from = 1, n = 1; from <= lastDay; from += 7, n++)
              (
                start: DateTime(start.year, start.month, from),
                end: DateTime(start.year, start.month, math.min(from + 7, lastDay + 1)),
                label: 'W$n',
                sub: '$from–${math.min(from + 6, lastDay)}',
                name: '$from – ${Fmt.dayMonth(DateTime(start.year, start.month, math.min(from + 6, lastDay)))}',
              ),
          ];
        case _Range.all:
          break;
      }
    }
    final last =
        _pickedDate ??
        (purchases.isEmpty ? DateTime.now() : purchases.map((r) => r.timestamp).reduce((a, b) => a.isAfter(b) ? a : b));
    return [for (var i = 6; i >= 0; i--) day(DateTime(last.year, last.month, last.day - i))];
  }

  Widget _spendingBars(Palette p, List<HistoryRecord> purchases) {
    final picked = _pickedDate;
    final days = [
      for (final bar in _bars(purchases))
        (
          bar: bar,
          amount: purchases
              .where((r) => !r.timestamp.isBefore(bar.start) && r.timestamp.isBefore(bar.end))
              .fold(0.0, (sum, r) => sum + r.toMYR),
        ),
    ];
    final maxDay = math.max(1.0, days.map((d) => d.amount).reduce(math.max));
    // The picked date is always the last bar, so it stays highlighted.
    final sel = picked != null ? days.length - 1 : _daySel;
    final total = days.fold(0.0, (sum, d) => sum + d.amount);
    final title = picked != null
        ? 'Daily spending'
        : switch (_range) {
            _Range.day => 'Spending by time',
            _Range.month => 'Spending by week',
            _ => 'Daily spending',
          };
    final period = picked != null
        ? 'Week to ${Fmt.dayMonth(picked)}'
        : switch (_range) {
            _Range.day => 'Today',
            _Range.week => 'This week',
            _Range.month => Fmt.monthYear(DateTime.now()),
            _Range.all => 'Latest 7 days',
          };

    return PLCard(
      child: Column(
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  sel != null
                      ? '${days[sel].bar.name} · ${Fmt.rm(days[sel].amount)}'
                      : '$period · ${Fmt.rm(total)}',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 11,
                    color: sel != null ? p.accent : p.textSub,
                    fontWeight: sel != null ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
          if (picked != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${Fmt.dayMonth(days.first.bar.start)} – ${Fmt.dayMonth(days.last.bar.start)} ${days.last.bar.start.year} · ${Fmt.rm(total)}',
                style: TextStyle(fontSize: 10, color: p.textSub),
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            height: 110,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() {
                        if (picked != null) {
                          _pickedDate = days[i].bar.start;
                        } else {
                          _daySel = _daySel == i ? null : i;
                        }
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              height: math.max(days[i].amount / maxDay * 72, days[i].amount > 0 ? 6 : 3),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                color: days[i].amount == 0
                                    ? p.track
                                    : sel == i
                                    ? p.accent
                                    : sel == null
                                    ? null
                                    : (p.isDark ? Brand.cyan.withValues(alpha: 0.3) : const Color(0xFFC9DBFB)),
                                gradient: days[i].amount > 0 && sel == null ? Brand.button : null,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              days[i].bar.label,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: sel == i ? FontWeight.w700 : FontWeight.w500,
                                color: sel == i ? p.accent : p.textSub,
                              ),
                            ),
                            Text(
                              days[i].bar.sub,
                              style: TextStyle(fontSize: 9, color: sel == i ? p.accent : p.textSub),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "By shop" card: how much was spent at each shop.
  List<Widget> _byShop(Palette p, List<MapEntry<String, double>> rows) {
    if (rows.isEmpty) return const [];
    return [
      PLCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.shopping_bag_outlined, size: 15, color: p.accent),
                const SizedBox(width: 6),
                Text(
                  'By shop',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(row.key, style: TextStyle(fontSize: 12, color: p.text)),
                    ),
                    Text(
                      Fmt.rm(row.value),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.accent),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
    ];
  }

  Widget _spendingHistory(AppServices s, Palette p, Trip trip, List<HistoryRecord> purchases) {
    return PLCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_outlined, size: 15, color: p.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'Spending history',
                    children: [
                      // Which filter the list follows, e.g. "· This week".
                      TextSpan(
                        text: ' · ${_pickedDate != null ? Fmt.dayMonth(_pickedDate!) : _range.label}',
                        style: TextStyle(fontWeight: FontWeight.w400, color: p.textSub),
                      ),
                    ],
                  ),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
                ),
              ),
              Material(
                color: p.soft,
                shape: StadiumBorder(side: BorderSide(color: p.softBorder)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => showPLSheet<void>(context, builder: (_) => _ExpenseSheet(trip: trip)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Text(
                      '+ Add expense',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.accent),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (purchases.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _pickedDate != null
                    ? 'No purchases on ${Fmt.longDate(_pickedDate!)}.'
                    : 'No spending logged for this period yet.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: p.textSub),
              ),
            ),
          for (var i = 0; i < purchases.length; i++)
            InkWell(
              onTap: () => showPLSheet<void>(
                context,
                builder: (_) => _ExpenseSheet(trip: trip, editing: purchases[i]),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  border: i < purchases.length - 1 ? Border(bottom: BorderSide(color: p.cardBorder, width: 0.6)) : null,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            purchases[i].shop ?? purchases[i].from,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
                          ),
                          Text(
                            '${Fmt.relativeDate(purchases[i].timestamp)}, ${Fmt.hhmm(purchases[i].timestamp)}'
                            '${purchases[i].kind == RecordKind.manualExpense ? ' · manual' : ''} · tap to edit',
                            style: TextStyle(fontSize: 10, color: p.textSub),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      Fmt.rm(purchases[i].toMYR),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.accent),
                    ),
                    const SizedBox(width: 8),
                    TintedIcon(
                      icon: Icons.delete_outline,
                      color: Brand.red,
                      background: p.dangerSoft,
                      size: 26,
                      onTap: () async {
                        final entry = purchases[i];
                        if (await _confirm(
                          context,
                          'Delete this entry?',
                          '${entry.shop ?? entry.from} (${Fmt.rm(entry.toMYR)}) will be removed from the budget.',
                        )) {
                          s.history.remove(entry.id);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ───────────── Donut ─────────────

class _BudgetDonut extends StatelessWidget {
  final double spent;
  final double budget;
  final _Segment? selected;
  final ValueChanged<_Segment> onSelect;

  /// Formats an RM amount in the trip's foreign currency (null for MYR trips).
  final String Function(double rm)? foreign;

  const _BudgetDonut({
    required this.spent,
    required this.budget,
    required this.selected,
    required this.onSelect,
    required this.foreign,
  });

  static Color get _usedColor => Brand.red;
  static Color get _leftColor => Brand.greenDark;
  static const double _size = 150, _radius = 58, _stroke = 18;

  double get _usedFraction => budget > 0 ? math.min(spent / budget, 1) : (spent > 0 ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final over = spent > budget;
    final left = math.max(budget - spent, 0.0);
    final segments = [
      (seg: _Segment.used, label: over ? 'Used (over budget)' : 'Used', amount: spent, color: _usedColor),
      (seg: _Segment.left, label: 'Left to spend', amount: left, color: _leftColor),
    ];
    final active = selected == null ? null : segments.firstWhere((x) => x.seg == selected);

    return PLCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Budget: used vs left',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              GestureDetector(
                onTapUp: (d) {
                  final seg = _hitTest(d.localPosition);
                  if (seg != null) onSelect(seg);
                },
                child: SizedBox(
                  width: _size,
                  height: _size,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: selected == null ? 0 : (selected == _Segment.used ? 1 : -1)),
                        duration: const Duration(milliseconds: 200),
                        builder: (_, t, _) => CustomPaint(
                          size: const Size.square(_size),
                          painter: _DonutPainter(
                            usedFraction: _usedFraction,
                            track: p.track,
                            usedEmphasis: t.clamp(0, 1),
                            leftEmphasis: (-t).clamp(0, 1),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 88,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              active?.label.toUpperCase() ?? 'USED',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: p.textSub,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                Fmt.rm(active?.amount ?? spent),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                  color: active?.color ?? (over ? Brand.red : p.text),
                                ),
                              ),
                            ),
                            if (active == null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text('Tap a colour', style: TextStyle(fontSize: 9, color: p.textSub)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    for (final x in segments)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GestureDetector(
                          onTap: () => onSelect(x.seg),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected == x.seg
                                  ? (p.isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF5F8FF))
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: selected == x.seg ? x.color : Colors.transparent),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(color: x.color, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${x.label}${budget > 0 ? ' · ${(x.amount / budget * 100).round()}%' : ''}',
                                        style: TextStyle(fontSize: 10, color: p.textSub),
                                      ),
                                      Text(
                                        Fmt.rm(x.amount),
                                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.text),
                                      ),
                                      if (foreign != null)
                                        Text(
                                          foreign!(x.amount),
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: p.textSub),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Which ring segment (if any) a tap landed on.
  _Segment? _hitTest(Offset pos) {
    final v = pos - const Offset(_size / 2, _size / 2);
    final dist = v.distance;
    if (dist < _radius - _stroke || dist > _radius + _stroke) return null;
    // Angle clockwise from 12 o'clock, 0..1 of a turn.
    final turn = ((math.atan2(v.dy, v.dx) + math.pi / 2) / (2 * math.pi)) % 1;
    return turn <= _usedFraction ? _Segment.used : _Segment.left;
  }
}

class _DonutPainter extends CustomPainter {
  final double usedFraction;
  final Color track;
  final double usedEmphasis;
  final double leftEmphasis;

  _DonutPainter({
    required this.usedFraction,
    required this.track,
    required this.usedEmphasis,
    required this.leftEmphasis,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const r = _BudgetDonut._radius, stroke = _BudgetDonut._stroke;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: r);
    canvas.drawCircle(
      rect.center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );

    final hasGap = usedFraction > 0.0005 && usedFraction < 0.9995;
    final gap = hasGap ? 3 / r : 0.0; // 3 px gap, in radians
    const start = -math.pi / 2;
    final used = usedFraction * 2 * math.pi;

    void arc(double from, double sweep, Color color, double emphasis, double otherEmphasis) {
      if (sweep <= 0.0005) return;
      canvas.drawArc(
        rect,
        from + gap / 2,
        math.max(sweep - gap, 0),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke + 6 * emphasis
          ..color = color.withValues(alpha: 1 - 0.65 * otherEmphasis),
      );
    }

    arc(start, used, _BudgetDonut._usedColor, usedEmphasis, leftEmphasis);
    arc(start + used, 2 * math.pi - used, _BudgetDonut._leftColor, leftEmphasis, usedEmphasis);
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.usedFraction != usedFraction ||
      old.track != track ||
      old.usedEmphasis != usedEmphasis ||
      old.leftEmphasis != leftEmphasis;
}

// ───────────── Sheets ─────────────

/// Browse & search trips like folders; tapping one makes it the active trip.
class _TripPickerSheet extends StatefulWidget {
  const _TripPickerSheet();

  @override
  State<_TripPickerSheet> createState() => _TripPickerSheetState();
}

class _TripPickerSheetState extends State<_TripPickerSheet> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_query, s.trips]),
      builder: (context, _) {
        final matched = s.trips.search(_query.text);
        final active = matched.where((t) => t.isActive).toList();
        final past = matched.where((t) => !t.isActive).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(
              title: 'Your trips',
              trailing: Material(
                color: p.soft,
                shape: StadiumBorder(side: BorderSide(color: p.accent)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () {
                    Navigator.of(context).pop();
                    showPLSheet<void>(context, builder: (_) => const _TripFormSheet());
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 14, color: p.accent),
                        const SizedBox(width: 4),
                        Text(
                          'New',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.accent),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            TextField(
              controller: _query,
              style: TextStyle(fontSize: 13, color: p.text),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search trips by name or country',
                hintStyle: TextStyle(fontSize: 13, color: p.textSub),
                prefixIcon: Icon(Icons.location_on_outlined, size: 16, color: p.textSub),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(Icons.close, size: 16, color: p.textSub),
                        onPressed: _query.clear,
                      ),
                filled: true,
                fillColor: p.card,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(99),
                  borderSide: BorderSide(color: p.cardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(99),
                  borderSide: BorderSide(color: p.accent),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (matched.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No trips match “${_query.text}”',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: p.textSub),
                ),
              ),
            ..._group(s, p, 'ACTIVE', active),
            ..._group(s, p, 'PAST', past),
          ],
        );
      },
    );
  }

  List<Widget> _group(AppServices s, Palette p, String label, List<Trip> trips) {
    if (trips.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
        child: Caption('$label · ${trips.length}', color: p.textSub),
      ),
      for (final t in trips) _row(s, p, t),
    ];
  }

  Widget _row(AppServices s, Palette p, Trip t) {
    final selected = s.trips.activeTripId == t.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PLCard(
        padding: const EdgeInsets.all(12),
        color: selected ? p.soft : p.card,
        borderColor: selected ? p.accent : p.cardBorder,
        onTap: () {
          s.trips.setActiveTrip(t.id);
          Navigator.of(context).pop();
        },
        child: Row(
          children: [
            Text(s.trips.flagOf(t), style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
                  ),
                  Text(
                    '${t.currency} · RM ${s.history.spentOn(t.id).toStringAsFixed(0)} / ${Fmt.wholeNumber(t.budget)}',
                    style: TextStyle(fontSize: 10, color: p.textSub),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  selected ? '● ACTIVE' : 'PAST',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    letterSpacing: 0.4,
                    color: selected ? Brand.greenDark : p.textSub,
                  ),
                ),
                const SizedBox(height: 2),
                Text(Fmt.relativeDate(s.history.lastActivityOf(t)), style: TextStyle(fontSize: 9, color: p.textSub)),
              ],
            ),
            IconButton(
              tooltip: 'Edit ${t.name}',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.edit_outlined, size: 18, color: p.accent),
              onPressed: () {
                Navigator.of(context).pop();
                showPLSheet<void>(context, builder: (_) => _TripFormSheet(trip: t));
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Create a trip budget (it becomes the active trip), or fix one: its
/// name, country and currency, or budget. An existing trip can be deleted.
class _TripFormSheet extends StatefulWidget {
  final Trip? trip;

  const _TripFormSheet({this.trip});

  @override
  State<_TripFormSheet> createState() => _TripFormSheetState();
}

class _TripFormSheetState extends State<_TripFormSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.trip?.name ?? '');
  late final TextEditingController _budget = TextEditingController(
    text: (widget.trip?.budget ?? 500).round().toString(),
  );
  late String _countryCode = widget.trip?.country ?? 'ID';
  late DateTime? _endsAt = widget.trip?.endsAt;
  bool _missingName = false;

  bool get _editing => widget.trip != null;

  @override
  void dispose() {
    _name.dispose();
    _budget.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final value = math.max(50, (int.tryParse(_budget.text) ?? 0) + delta);
    _budget.text = '$value';
  }

  void _save(AppServices s) {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _missingName = true);
      return;
    }
    final destination = s.trips.destinations.firstWhere(
      (d) => d.countryCode == _countryCode,
      orElse: () => s.trips.destinations.first,
    );
    final budget = math.max(TripService.minBudget, double.tryParse(_budget.text) ?? 500);
    final trip = widget.trip;
    if (trip == null) {
      s.trips.createTrip(
        name: name,
        country: destination.countryCode,
        currency: destination.currency,
        budget: budget,
        endsAt: _endsAt,
      );
    } else {
      s.trips.updateTrip(
        trip.id,
        name: name,
        country: destination.countryCode,
        currency: destination.currency,
        budget: budget,
        endsAt: _endsAt,
      );
    }
    Navigator.of(context).pop();
  }

  Future<void> _pickEnd() async {
    final start = widget.trip?.startedAt ?? DateTime.now();
    final first = DateTime(start.year, start.month, start.day);
    final date = await showDatePicker(
      context: context,
      initialDate: _endsAt != null && !_endsAt!.isBefore(first) ? _endsAt! : first,
      firstDate: first,
      lastDate: DateTime(first.year + 2, first.month, first.day),
      helpText: 'Last day of the trip',
    );
    if (date != null && mounted) setState(() => _endsAt = date);
  }

  Future<void> _delete(AppServices s) async {
    final trip = widget.trip!;
    if (s.trips.trips.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You need at least one trip. Edit this one instead, or add a new trip first.')),
      );
      return;
    }
    final entries = s.history.records.where((r) => r.tripId == trip.id).length;
    final ok = await _confirm(
      context,
      'Delete “${trip.name}”?',
      entries == 0
          ? 'This trip and its budget will be deleted.'
          : 'This trip, its budget and ${Fmt.plural(entries, 'saved entry')} will be deleted. This cannot be undone.',
    );
    if (!ok || !mounted) return;
    s.history.removeTrip(trip.id);
    s.trips.deleteTrip(trip.id);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final p = Palette.of(context);
    final known = s.trips.destinations.any((d) => d.countryCode == _countryCode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(
          title: _editing ? 'Edit trip' : 'New trip budget',
          subtitle: _editing ? 'Fix the name, country or budget. Saved entries keep their own currency.' : null,
        ),
        const Align(alignment: Alignment.centerRight, child: RequiredNote()),
        Caption('TRIP NAME', color: p.textSub, required: true),
        const SizedBox(height: 4),
        PLTextField(
          controller: _name,
          hint: 'e.g. Bali holiday, Grocery run',
          autofocus: !_editing,
          onChanged: _missingName ? (_) => setState(() => _missingName = false) : null,
        ),
        if (_missingName)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text('Please give the trip a name.', style: TextStyle(fontSize: 11, color: Brand.red)),
          ),
        const SizedBox(height: 16),
        Caption('BUDGET (RM)', color: p.textSub, required: true),
        const SizedBox(height: 4),
        Row(
          children: [
            StepButton(symbol: '−', size: 36, onTap: () => _step(-50)),
            const SizedBox(width: 8),
            Expanded(
              child: PLTextField(
                controller: _budget,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.accent),
              ),
            ),
            const SizedBox(width: 8),
            StepButton(symbol: '+', size: 36, onTap: () => _step(50)),
          ],
        ),
        const SizedBox(height: 16),
        Caption('COUNTRY & CURRENCY', color: p.textSub, required: true),
        const SizedBox(height: 4),
        _SheetDropdown<String>(
          value: known ? _countryCode : s.trips.destinations.first.countryCode,
          options: [
            for (final d in s.trips.destinations)
              (d.countryCode, '${s.trips.flagOfCountry(d.countryCode)} ${d.country} · ${d.currency}'),
          ],
          onChanged: (code) => setState(() => _countryCode = code),
        ),
        const SizedBox(height: 16),
        Caption('END DATE (OPTIONAL)', color: p.textSub),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickEnd,
                icon: Icon(Icons.event_outlined, size: 18, color: p.accent),
                label: Text(
                  _endsAt == null ? 'No end date' : Fmt.longDate(_endsAt!),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _endsAt == null ? p.textSub : p.text,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  backgroundColor: p.input,
                  side: BorderSide(color: p.cardBorder),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            if (_endsAt != null)
              IconButton(
                tooltip: 'Remove end date',
                onPressed: () => setState(() => _endsAt = null),
                icon: Icon(Icons.close, size: 18, color: p.textSub),
              ),
          ],
        ),
        const SizedBox(height: 20),
        GradientButton(
          label: _editing ? 'Save changes' : 'Create budget',
          icon: _editing ? Icons.check : Icons.add,
          height: 50,
          fontSize: 14,
          onTap: () => _save(s),
        ),
        if (_editing) ...[
          const SizedBox(height: 10),
          OutlinePillButton(
            label: 'Delete trip',
            icon: Icons.delete_outline,
            color: Brand.red,
            background: Brand.red.withValues(alpha: 0.08),
            borderColor: Brand.red.withValues(alpha: 0.3),
            onTap: () => _delete(s),
          ),
        ],
      ],
    );
  }
}

/// Asks before something is deleted. Returns true when the user agrees.
Future<bool> _confirm(BuildContext context, String title, String message) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            'Delete',
            style: TextStyle(color: Brand.red, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Log a cash purchase that couldn't be scanned; it deducts the trip budget.
class _ExpenseSheet extends StatefulWidget {
  final Trip trip;

  /// Entry being corrected; null when adding a new expense.
  final HistoryRecord? editing;

  const _ExpenseSheet({required this.trip, this.editing});

  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  late final HistoryRecord? _old = widget.editing;
  late final TextEditingController _name = TextEditingController(text: _old?.shop ?? _old?.from ?? '');

  /// Old entries without a typed amount are edited in ringgit.
  late final TextEditingController _amount = TextEditingController(text: _startAmount());
  late String _currency = _old == null ? widget.trip.currency : (_old.amount != null ? _old.fromCurrency : 'MYR');
  late String _tripId = _old?.tripId ?? widget.trip.id;

  /// When it was paid. Lets users log something they forgot on the day.
  late DateTime _date = _old?.timestamp ?? DateTime.now();

  String _startAmount() {
    final old = _old;
    if (old == null) return '';
    final value = old.amount ?? old.toMYR;
    return value.toStringAsFixed(value >= 1000 ? 0 : 2);
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  double get _value => double.tryParse(_amount.text) ?? 0;

  /// New expenses use the live rate. An entry already saved keeps the rate
  /// it was paid at unless its currency is changed.
  double _toMYR(AppServices s) {
    final paidAt = _old?.rate;
    if (paidAt != null && paidAt > 0 && _currency == _old?.fromCurrency) return _value / paidAt;
    return s.rates.convertToMYR(_value, _currency);
  }

  void _save(AppServices s) {
    if (_value <= 0) return;
    final label = _name.text.trim().isEmpty ? (_old?.shop ?? 'Manual expense') : _name.text.trim();
    final old = _old;
    if (old != null) {
      final oldLabel = old.shop ?? old.from;
      s.history.update(
        old.copyWith(
          // Checkouts read "Shop · 4 items": keep the item count.
          from: old.kind == RecordKind.cashier ? old.from.replaceFirst(oldLabel, label) : label,
          shop: label,
          fromCurrency: _currency,
          amount: _value,
          toMYR: _toMYR(s),
          tripId: _tripId,
          timestamp: _date,
        ),
      );
      Navigator.of(context).pop();
      return;
    }
    s.history.add(
      from: label,
      fromCurrency: _currency,
      toMYR: _toMYR(s),
      country: widget.trip.name,
      kind: RecordKind.manualExpense,
      shop: label,
      tripId: widget.trip.id,
      amount: _value,
      timestamp: _date,
    );
    Navigator.of(context).pop();
  }

  /// Picks the day it was paid; the time of day is kept as it was.
  Future<void> _pickDate() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(now) ? now : _date,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      helpText: 'When was it paid?',
    );
    if (day == null || !mounted) return;
    var date = DateTime(day.year, day.month, day.day, _date.hour, _date.minute, _date.second);
    if (date.isAfter(now)) date = now;
    setState(() => _date = date);
  }

  Widget _dateField(Palette p) {
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.cardBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _pickDate,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(Icons.calendar_month_outlined, size: 16, color: p.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  Fmt.sameDay(_date, DateTime.now()) ? 'Today · ${Fmt.longDate(_date)}' : Fmt.longDate(_date),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
                ),
              ),
              Text('Change', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.accent)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_amount, s.rates]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(
            title: _old == null ? 'Add expense' : 'Edit entry',
            subtitle: _old == null
                ? 'For cash purchases you couldn’t scan — it counts against ${widget.trip.name}’s budget.'
                : 'Fix the name, amount, currency, date or trip of this entry.',
          ),
          Align(alignment: Alignment.centerRight, child: RequiredNote()),
          Caption('WHAT WAS IT FOR', color: p.textSub),
          const SizedBox(height: 4),
          PLTextField(controller: _name, hint: 'e.g. Taxi, street food, tip', autofocus: true),
          const SizedBox(height: 16),
          Caption('AMOUNT', color: p.textSub, required: true),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.cardBorder),
                ),
                child: Text(
                  s.rates.symbolOf(_currency),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.textSub),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PLTextField(
                  controller: _amount,
                  hint: '0.00',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.accent),
                ),
              ),
            ],
          ),
          if (_value > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 2),
              child: Text('≈ ${Fmt.rm(_toMYR(s))}', style: TextStyle(fontSize: 11, color: p.textSub)),
            ),
          const SizedBox(height: 16),
          Caption('CURRENCY', color: p.textSub, required: true),
          const SizedBox(height: 4),
          _SheetDropdown<String>(
            value: _currency,
            options: [for (final c in s.rates.allCurrencies) (c, '${s.rates.flagOf(c)} $c – ${s.rates.nameOf(c)}')],
            onChanged: (c) => setState(() => _currency = c),
          ),
          const SizedBox(height: 16),
          Caption('DATE', color: p.textSub, required: true),
          const SizedBox(height: 4),
          _dateField(p),
          if (_old != null) ...[
            const SizedBox(height: 16),
            Caption('TRIP', color: p.textSub, required: true),
            const SizedBox(height: 4),
            _SheetDropdown<String>(
              value: s.trips.byId(_tripId) == null ? s.trips.activeTripId : _tripId,
              options: [for (final t in s.trips.trips) (t.id, '${s.trips.flagOf(t)} ${t.name}')],
              onChanged: (id) => setState(() => _tripId = id),
            ),
          ],
          const SizedBox(height: 20),
          GradientButton(
            label: _old == null ? 'Add to budget' : 'Save changes',
            icon: _old == null ? Icons.add : Icons.check,
            height: 50,
            fontSize: 14,
            onTap: _value > 0 ? () => _save(s) : null,
          ),
          if (_old != null) ...[
            const SizedBox(height: 10),
            OutlinePillButton(
              label: 'Delete entry',
              icon: Icons.delete_outline,
              color: Brand.red,
              background: Brand.red.withValues(alpha: 0.08),
              borderColor: Brand.red.withValues(alpha: 0.3),
              onTap: () async {
                final old = _old;
                if (await _confirm(context, 'Delete this entry?', 'It will be removed from the budget.')) {
                  s.history.remove(old.id);
                  if (context.mounted) Navigator.of(context).pop();
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Full-width dropdown styled like the sheet's text fields.
class _SheetDropdown<T> extends StatelessWidget {
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  const _SheetDropdown({required this.value, required this.options, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return PLDropdown<T>(
      value: value,
      expand: true,
      radius: 12,
      background: p.card,
      borderColor: p.cardBorder,
      arrowColor: p.textSub,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
      options: options,
      onChanged: onChanged,
    );
  }
}
