import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../models/history_record.dart';
import '../services/app_services.dart';
import 'app_routes.dart';
import 'formatters.dart';
import 'theme.dart';
import 'widgets.dart';

enum _KindFilter { all, purchases, checks }

/// Saved conversions & purchases, filterable by trip and type.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const String _allTrips = 'all';

  String _tripFilter = _allTrips;
  _KindFilter _kindFilter = _KindFilter.all;

  static const Map<RecordKind, IconData> _kindIcons = {
    RecordKind.price: Icons.photo_camera_outlined,
    RecordKind.manual: Icons.keyboard_alt_outlined,
    RecordKind.manualExpense: Icons.receipt_long_outlined,
    RecordKind.cashier: Icons.shopping_bag_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return AppScaffold(
      tab: AppRoutes.history,
      child: ListenableBuilder(
        listenable: Listenable.merge([s.auth, s.history, s.settings, s.trips]),
        builder: (context, _) {
          final p = Palette.of(context);
          final guest = s.auth.isGuest;
          final records = s.history.records;
          final autoClear = s.settings.autoClear;
          final retention = s.settings.retentionDays;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppHeader(trailing: CartIconButton()),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: ScreenTitle(
                  title: 'Scan history',
                  trailing: guest
                      ? null
                      : Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: autoClear ? const Color(0xFFF1E9FC) : const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            autoClear ? 'Auto-clear ${retention}d' : 'Auto-clear off',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w500,
                              color: autoClear ? Brand.purple : Brand.blue,
                            ),
                          ),
                        ),
                ),
              ),
              if (guest)
                Expanded(child: _guestLocked(p))
              else if (records.isEmpty)
                Expanded(child: _emptyState(p))
              else ...[
                _filters(s, p),
                Expanded(child: _list(s, p, records, autoClear, retention)),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _filters(AppServices s, Palette p) {
    final style = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text);
    final tripExists = _tripFilter == _allTrips || s.trips.byId(_tripFilter) != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: PLDropdown<String>(
              value: tripExists ? _tripFilter : _allTrips,
              expand: true,
              background: p.card,
              borderColor: p.cardBorder,
              arrowColor: p.textSub,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              style: style,
              options: [(_allTrips, 'All trips'), for (final t in s.trips.trips) (t.id, t.name)],
              onChanged: (v) => setState(() => _tripFilter = v),
            ),
          ),
          const SizedBox(width: 8),
          PLDropdown<_KindFilter>(
            value: _kindFilter,
            background: p.card,
            borderColor: p.cardBorder,
            arrowColor: p.textSub,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            style: style,
            options: const [
              (_KindFilter.all, 'All'),
              (_KindFilter.purchases, 'Purchases'),
              (_KindFilter.checks, 'Price checks'),
            ],
            onChanged: (v) => setState(() => _kindFilter = v),
          ),
        ],
      ),
    );
  }

  Widget _list(AppServices s, Palette p, List<HistoryRecord> records, bool autoClear, int retention) {
    final shown = records.where((r) {
      final tripOk = _tripFilter == _allTrips || r.tripId == _tripFilter;
      final kindOk = switch (_kindFilter) {
        _KindFilter.all => true,
        _KindFilter.purchases => r.isPurchase,
        _KindFilter.checks => !r.isPurchase,
      };
      return tripOk && kindOk;
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, kNavClearance),
      children: [
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              'No records match these filters.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: p.textSub),
            ),
          ),
        for (var i = 0; i < shown.length; i++) _row(s, p, shown[i], showDivider: i < shown.length - 1),
        const SizedBox(height: 16),
        PLCard(
          color: p.soft,
          borderColor: p.softBorder,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          onTap: () => AppRoutes.go(context, AppRoutes.account),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  autoClear ? 'Auto-clearing after $retention days' : 'Auto-clear is off',
                  style: TextStyle(fontSize: 11, color: p.textSub),
                ),
              ),
              Text(
                'Manage →',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: p.accent),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(AppServices s, Palette p, HistoryRecord r, {required bool showDivider}) {
    final (badgeBg, badgeFg) = CurrencyBadgeColors.badge(r.fromCurrency);
    final trip = s.trips.byId(r.tripId);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: showDivider ? Border(bottom: BorderSide(color: p.divider, width: 0.6)) : null,
      ),
      child: Row(
        children: [
          TintedIcon(
            icon: _kindIcons[r.kind]!,
            color: p.accent,
            background: p.isDark ? p.soft : const Color(0xFFEAF1FE),
            radius: 12,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${r.from} → ${Fmt.rm(r.toMYR)}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.text),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(4)),
                      child: Text(
                        r.fromCurrency,
                        style: TextStyle(fontSize: 8, fontWeight: FontWeight.w500, color: badgeFg),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${Fmt.timeAgo(r.timestamp)} · ${trip?.name ?? r.country}',
                  style: TextStyle(fontSize: 10, color: p.textSub),
                ),
              ],
            ),
          ),
          // Price checks can be re-added to the cart; purchases are already paid.
          if (!r.isPurchase) ...[
            const SizedBox(width: 8),
            TintedIcon(
              icon: Icons.add,
              color: p.accent,
              background: p.isDark ? Brand.cyan.withValues(alpha: 0.12) : const Color(0xFFEFF6FF),
              size: 30,
              onTap: () {
                s.cart.add(
                  originalPrice: r.from.replaceFirst(RegExp(r'^[^\d]*'), ''),
                  originalCurrency: r.fromCurrency,
                  convertedPrice: r.toMYR,
                  tripId: s.trips.activeTripId,
                );
                AppRoutes.go(context, AppRoutes.cart);
              },
            ),
          ],
          const SizedBox(width: 8),
          TintedIcon(
            icon: Icons.delete_outline,
            color: Brand.red,
            background: Brand.red.withValues(alpha: 0.08),
            size: 30,
            onTap: () => s.history.remove(r.id),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(Palette p) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 0, 40, kNavClearance),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 60,
            height: 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.soft, shape: BoxShape.circle),
            child: const Text('🔍', style: TextStyle(fontSize: 26)),
          ),
          const SizedBox(height: 16),
          Text(
            'No conversions yet',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.text),
          ),
          const SizedBox(height: 6),
          Text(
            'Scan or enter a price and it will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: p.textSub),
          ),
          const SizedBox(height: 20),
          GradientButton(label: 'Scan a price', expand: false, onTap: () => AppRoutes.go(context, AppRoutes.scan)),
        ],
      ),
    );
  }

  /// Blurred placeholder rows behind a "log in" card.
  Widget _guestLocked(Palette p) {
    return Stack(
      children: [
        Positioned.fill(
          child: Opacity(
            opacity: 0.18,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
              child: ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: 60),
                children: [
                  for (var i = 0; i < 6; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: p.divider, width: 0.6)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: p.isDark ? Brand.cyan.withValues(alpha: 0.15) : const Color(0xFFEAF1FE),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FractionallySizedBox(
                                  widthFactor: 0.7,
                                  child: Container(
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: p.isDark ? Colors.white.withValues(alpha: 0.2) : const Color(0xFFDDDDDD),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                FractionallySizedBox(
                                  widthFactor: 0.4,
                                  child: Container(
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: p.isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFEEEEEE),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, kNavClearance),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              decoration: BoxDecoration(
                color: p.isDark ? const Color(0xE6080E28) : const Color(0xF2FFFFFF),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: p.isDark ? Brand.cyan.withValues(alpha: 0.25) : const Color(0xFFDBEAFE)),
                boxShadow: [
                  BoxShadow(
                    color: p.isDark ? Brand.cyan.withValues(alpha: 0.1) : Brand.blue.withValues(alpha: 0.08),
                    blurRadius: 28,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const GuestLock(
                title: 'History not saved',
                message:
                    'As a guest, your scans are never saved. Log in to keep a full history of every conversion across devices.',
                showContinue: true,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
