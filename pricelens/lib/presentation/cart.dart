import 'package:flutter/material.dart';

import '../models/cart_item.dart';
import '../services/app_services.dart';
import 'app_routes.dart';
import 'budget_alert.dart';
import 'formatters.dart';
import 'theme.dart';
import 'widgets.dart';

/// Cart page: items added from the scanner or the keypad.
///
/// Each item belongs to a trip. Checkout saves the purchase and takes each
/// item from the budget of its trip.
class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return AppScaffold(
      child: ListenableBuilder(
        listenable: Listenable.merge([s.cart, s.trips, s.history, s.auth]),
        builder: (context, _) {
          final p = Palette.of(context);
          // Only the items scroll; the budget above and the total below stay put.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppHeader(showBack: true),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: ScreenTitle(title: 'Cart'),
              ),
              if (!s.auth.isGuest) _budgetBanner(s, p),
              Expanded(
                child: s.cart.isEmpty
                    ? _emptyState(context, p)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                        itemCount: s.cart.count,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, i) => _CartRow(item: s.cart.items[i]),
                      ),
              ),
              if (!s.cart.isEmpty)
                Container(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 12 + MediaQuery.paddingOf(context).bottom),
                  decoration: BoxDecoration(
                    color: p.sheet,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                    border: Border(top: BorderSide(color: p.cardBorder)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: p.isDark ? 0.4 : 0.08),
                        blurRadius: 24,
                        offset: const Offset(0, -6),
                      ),
                    ],
                  ),
                  child: _totalPanel(context, s, p),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _budgetBanner(AppServices s, Palette p) {
    final trip = s.trips.activeTrip;
    final spent = s.history.spentOn(trip.id);
    final afterCart = trip.budget - spent - s.cart.totalMYR;
    final over = afterCart < 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: PLCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined, size: 14, color: p.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    trip.name,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.text),
                  ),
                ),
                Text(
                  '${Fmt.rm(spent)} / ${Fmt.wholeNumber(trip.budget)}',
                  style: TextStyle(fontSize: 10, color: p.textSub),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _ProgressTrack(fraction: trip.budget <= 0 ? 1 : spent / trip.budget),
            const SizedBox(height: 8),
            // Wraps onto two lines when large text does not fit on one.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text('Now in cart: ${Fmt.rm(s.cart.totalMYR)}', style: TextStyle(fontSize: 11, color: p.textSub)),
                Text(
                  over ? '${Fmt.rm(-afterCart)} over after' : '${Fmt.rm(afterCart)} left after',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: over ? Brand.red : Brand.greenDark,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context, Palette p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: kNavClearance),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shopping_bag_outlined,
              size: 56,
              color: p.isDark ? const Color(0xFF2A4A7A) : const Color(0xFFDDDDDD),
            ),
            const SizedBox(height: 16),
            Text(
              'Cart is empty',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.text),
            ),
            const SizedBox(height: 4),
            Text('Scan prices to add items', style: TextStyle(fontSize: 11, color: p.textSub)),
            const SizedBox(height: 16),
            GradientButton(label: 'Scan price', expand: false, onTap: () => AppRoutes.go(context, AppRoutes.scan)),
          ],
        ),
      ),
    );
  }

  Widget _totalPanel(BuildContext context, AppServices s, Palette p) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: p.isDark ? const Color(0xFF101A3E) : const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.softBorder),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Text('CART TOTAL · MYR', style: TextStyle(fontSize: 10, color: p.textSub)),
                  const Spacer(),
                  GestureDetector(
                    onTap: s.cart.clear,
                    child: Text(
                      'Clear all',
                      style: TextStyle(fontSize: 11, color: Brand.red, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    Fmt.rm(s.cart.totalMYR),
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.accent),
                  ),
                  const Spacer(),
                  Text(Fmt.plural(s.cart.count, 'item'), style: TextStyle(fontSize: 10, color: p.textSub)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              flex: 10,
              child: OutlinePillButton(
                label: 'Scan next',
                icon: Icons.crop_free,
                onTap: () => AppRoutes.go(context, AppRoutes.scan),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 14,
              child: GradientButton(
                label: s.auth.isGuest ? 'Log in to checkout' : 'Checkout',
                icon: Icons.check_circle_outline,
                onTap: () => s.auth.isGuest ? AppRoutes.go(context, AppRoutes.profile) : _startCheckout(context, s),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Warns first when the cart would take a trip over its budget, so the
/// user can still remove items; otherwise goes straight to checkout.
Future<void> _startCheckout(BuildContext context, AppServices s) async {
  if (!await confirmCheckoutOverBudget(context, s)) return;
  if (context.mounted) await showPLSheet<void>(context, builder: (_) => const _CheckoutSheet());
}

class _ProgressTrack extends StatelessWidget {
  final double fraction;

  const _ProgressTrack({required this.fraction});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Container(
        height: 8,
        color: p.track,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: fraction.clamp(0.0, 1.0),
          child: Container(decoration: BoxDecoration(gradient: Brand.button)),
        ),
      ),
    );
  }
}

class _CartRow extends StatelessWidget {
  final CartItem item;

  const _CartRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final p = Palette.of(context);
    final (badgeBg, badgeFg) = CurrencyBadgeColors.badge(item.originalCurrency);
    return PLCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${item.originalCurrency} ${item.originalPrice}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.text),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(4)),
                      child: Text(
                        item.originalCurrency,
                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w500, color: badgeFg),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  Fmt.rm(item.convertedPrice),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: p.accent),
                ),
                const SizedBox(height: 6),
                // Which trip's budget this item will be deducted from.
                PLDropdown<String>(
                  value: s.trips.byId(item.tripId) != null ? item.tripId : s.trips.activeTripId,
                  leading: Icon(Icons.account_balance_wallet_outlined, size: 12, color: p.accent),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: p.accent),
                  options: [for (final t in s.trips.trips) (t.id, '${s.trips.flagOf(t)} ${t.name}')],
                  onChanged: (tripId) => s.cart.moveToTrip(item.id, tripId),
                ),
              ],
            ),
          ),
          TintedIcon(
            icon: Icons.delete_outline,
            color: Brand.red,
            background: p.dangerSoft,
            onTap: () => s.cart.remove(item.id),
          ),
        ],
      ),
    );
  }
}

/// Checkout: name the shop, review how the total splits across trips, confirm.
class _CheckoutSheet extends StatefulWidget {
  const _CheckoutSheet();

  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet> {
  final TextEditingController _shop = TextEditingController();

  @override
  void dispose() {
    _shop.dispose();
    super.dispose();
  }

  /// Cart items grouped by the trip they are assigned to.
  Map<String, List<CartItem>> _groups(AppServices s) {
    final groups = <String, List<CartItem>>{};
    for (final item in s.cart.items) {
      final tripId = s.trips.byId(item.tripId) != null ? item.tripId : s.trips.activeTripId;
      groups.putIfAbsent(tripId, () => []).add(item);
    }
    return groups;
  }

  /// Saves the shop, the checkout and one purchase per trip, then empties
  /// the cart and shows Insights.
  void _confirm(AppServices s) {
    s.history.checkout(
      shopName: _shop.text.trim(),
      itemsByTrip: {
        for (final MapEntry(key: tripId, value: items) in _groups(s).entries)
          tripId: [
            for (final i in items) (price: i.originalPrice, currency: i.originalCurrency, toMYR: i.convertedPrice),
          ],
      },
    );
    s.cart.clear();
    final navigator = Navigator.of(context)..pop();
    AppRoutes.goWith(navigator, AppRoutes.insights);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    // Keeps the totals in step with the live rates while the sheet is open.
    return ListenableBuilder(listenable: s.rates, builder: (context, _) => _content(context, s));
  }

  Widget _content(BuildContext context, AppServices s) {
    final p = Palette.of(context);
    final total = s.cart.totalMYR;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle(
          title: 'Checkout — confirm shop',
          subtitle: 'Names where you spent and which trip it belongs to.',
        ),
        Caption('SHOP NAME', color: p.textSub),
        const SizedBox(height: 4),
        PLTextField(controller: _shop, hint: 'e.g. Pepito Market'),
        const SizedBox(height: 16),
        Caption('GOES TO THESE TRIPS', color: p.textSub),
        const SizedBox(height: 8),
        for (final MapEntry(key: tripId, value: items) in _groups(s).entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: p.soft,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.softBorder, width: 0.6),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${s.trips.flagOf(s.trips.byId(tripId)!)} ${s.trips.byId(tripId)!.name} · ${Fmt.plural(items.length, 'item')}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
                    ),
                  ),
                  Text(
                    Fmt.rm(items.fold(0.0, (sum, i) => sum + i.convertedPrice)),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.accent),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
          child: Row(
            children: [
              Text('Total deducting now', style: TextStyle(fontSize: 12, color: p.textSub)),
              const Spacer(),
              Text(
                Fmt.rm(total),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.accent),
              ),
            ],
          ),
        ),
        for (final tripId in _groups(s).keys)
          if (overBudgetBy(s, tripId) > 0) _overBudgetWarning(p, s, tripId),
        GradientButton(
          label: 'Confirm deduct',
          icon: Icons.check_circle_outline,
          fontSize: 14,
          onTap: () => _confirm(s),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: TextStyle(fontSize: 12, color: p.textSub)),
        ),
      ],
    );
  }

  /// Red note shown above the confirm button when this checkout takes a
  /// trip past its budget. The user can still go ahead.
  Widget _overBudgetWarning(Palette p, AppServices s, String tripId) {
    final trip = s.trips.byId(tripId)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: p.dangerSoft,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Brand.red.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Brand.red, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Likely over budget: ${trip.name} will be ${Fmt.rm(overBudgetBy(s, tripId))} '
                'over its RM ${Fmt.wholeNumber(trip.budget)} budget after this checkout.',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Brand.red),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
