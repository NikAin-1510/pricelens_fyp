import 'dart:async';

import 'package:flutter/material.dart';

import '../models/history_record.dart';
import '../services/app_services.dart';
import 'app_routes.dart';
import 'formatters.dart';
import 'theme.dart';
import 'widgets.dart';

/// Manual input page: a keypad for prices the camera can't read.
///
/// Works offline with the saved rates and adds the price straight to the
/// cart.
class ManualInputScreen extends StatefulWidget {
  const ManualInputScreen({super.key});

  @override
  State<ManualInputScreen> createState() => _ManualInputScreenState();
}

class _AddedToast {
  final int key;
  final String label;
  final double rm;
  final String cartItemId;
  final String? recordId;

  const _AddedToast(this.key, this.label, this.rm, this.cartItemId, this.recordId);
}

class _ManualInputScreenState extends State<ManualInputScreen> {
  static const int _maxDigits = 12;
  static const List<String> _keys = ['7', '8', '9', '4', '5', '6', '1', '2', '3', '.', '0', '<'];

  String _price = '';

  /// Currency picked by hand; null means "follow GPS / detected currency".
  String? _picked;
  String _error = '';
  _AddedToast? _toast;
  Timer? _toastTimer;

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }

  void _press(String key) {
    setState(() {
      _error = '';
      if (key == 'C') {
        _price = '';
      } else if (key == '<') {
        if (_price.isNotEmpty) _price = _price.substring(0, _price.length - 1);
      } else if (key == '.') {
        if (!_price.contains('.')) _price = _price.isEmpty ? '0.' : '$_price.';
      } else if (_price == '0') {
        _price = key;
      } else if (_price.replaceAll('.', '').length < _maxDigits) {
        _price += key;
      }
    });
  }

  void _add(AppServices s, String currency) {
    final amount = double.tryParse(_price) ?? 0;
    if (amount <= 0) {
      setState(() => _error = 'Enter an amount first');
      return;
    }
    final converted = s.rates.convertToMYR(amount, currency);
    final shown = Fmt.typedAmount(_price.endsWith('.') ? _price.substring(0, _price.length - 1) : _price);
    final item = s.cart.add(
      originalPrice: shown,
      originalCurrency: currency,
      convertedPrice: converted,
      tripId: s.trips.activeTripId,
    );
    final record = s.history.add(
      from: '${s.rates.symbolOf(currency)} $shown',
      fromCurrency: currency,
      toMYR: converted,
      country: s.rates.countryOf(currency),
      kind: RecordKind.manual,
    );
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 3200), () {
      if (mounted) setState(() => _toast = null);
    });
    setState(() {
      _toast = _AddedToast(
        DateTime.now().millisecondsSinceEpoch,
        '${s.rates.symbolOf(currency)} $shown',
        converted,
        item.id,
        record?.id,
      );
      _price = '';
    });
  }

  void _undo(AppServices s) {
    final toast = _toast;
    if (toast == null) return;
    s.cart.remove(toast.cartItemId);
    if (toast.recordId != null) s.history.remove(toast.recordId!);
    _toastTimer?.cancel();
    setState(() => _toast = null);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return AppScaffold(
      showNav: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([s.cart, s.rates, s.settings]),
        builder: (context, _) {
          final p = Palette.of(context);
          final usingGps = s.settings.gps && _picked == null;
          final currency = _picked ?? s.settings.detectedCurrency;
          final converted = s.rates.convertToMYR(double.tryParse(_price) ?? 0, currency);

          return Stack(
            children: [
              Column(
                children: [
                  const AppHeader(showBack: true),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      children: [
                        ScreenTitle(title: 'Manual Calculator'),
                        const SizedBox(height: 12),
                        _currencyRow(s, p, currency, usingGps),
                        const SizedBox(height: 12),
                        _display(s, p, currency, converted),
                        if (_error.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(_error, style: TextStyle(fontSize: 11, color: Brand.red)),
                          ),
                        const SizedBox(height: 12),
                        _keypad(p),
                        const SizedBox(height: 12),
                        _cartSummary(s, p),
                        if (s.cart.count > 0) ...[const SizedBox(height: 10), _inCartChips(s, p)],
                        const SizedBox(height: 12),
                        GradientButton(
                          label: 'Add to Cart',
                          icon: Icons.add,
                          height: 52,
                          fontSize: 14,
                          onTap: () => _add(s, currency),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_toast != null) Positioned(left: 20, right: 20, top: 58, child: _toastCard(s, p, _toast!)),
            ],
          );
        },
      ),
    );
  }

  Widget _currencyRow(AppServices s, Palette p, String currency, bool usingGps) {
    final chipColor = usingGps ? Brand.green : p.accent;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: usingGps ? p.successSoft : p.soft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: usingGps ? p.successBorder : p.softBorder),
          ),
          child: Row(
            children: [
              Icon(Icons.location_on_outlined, size: 13, color: chipColor),
              const SizedBox(width: 5),
              Text(
                usingGps ? 'GPS' : 'Manual',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: chipColor),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: PLDropdown<String>(
            value: currency,
            expand: true,
            radius: 12,
            background: p.card,
            borderColor: p.cardBorder,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
            options: [for (final c in s.rates.allCurrencies) (c, '${s.rates.flagOf(c)} $c – ${s.rates.nameOf(c)}')],
            onChanged: (c) => setState(() => _picked = c),
          ),
        ),
        if (!usingGps) ...[
          const SizedBox(width: 8),
          OutlinePillButton(
            label: 'Use GPS',
            height: 36,
            fontSize: 10,
            color: p.accent,
            background: Colors.transparent,
            onTap: () => setState(() => _picked = null),
          ),
        ],
      ],
    );
  }

  Widget _display(AppServices s, Palette p, String currency, double converted) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _error.isNotEmpty ? Brand.red : p.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Caption('YOU PAY · $currency')),
              GestureDetector(
                onTap: () => _press('C'),
                child: Text(
                  'Clear',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: p.textSub),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${s.rates.symbolOf(currency)} ${Fmt.typedAmount(_price)}',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                height: 1.1,
                color: _price.isEmpty ? p.muted : p.text,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: p.divider),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('Converted total', style: TextStyle(fontSize: 10, color: p.textSub)),
              const Spacer(),
              Text(
                Fmt.rm(converted),
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: p.accent),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _keypad(Palette p) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.1,
      children: [
        for (final k in _keys)
          Material(
            color: p.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: p.cardBorder),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _press(k),
              child: Center(
                child: k == '<'
                    ? Icon(Icons.backspace_outlined, size: 20, color: p.text)
                    : Text(
                        k,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: p.text),
                      ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _cartSummary(AppServices s, Palette p) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: p.soft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.softBorder),
      ),
      child: Row(
        children: [
          Text(
            '${Fmt.plural(s.cart.count, 'item')} · ${Fmt.rm(s.cart.totalMYR)}',
            style: TextStyle(fontSize: 11, color: p.textSub),
          ),
          const Spacer(),
          GestureDetector(
            onTap: () => AppRoutes.go(context, AppRoutes.cart),
            child: Text(
              'View cart →',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.accent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _inCartChips(AppServices s, Palette p) {
    final recent = s.cart.items.reversed.toList();
    return SizedBox(
      height: 26,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: recent.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          if (i == 0) {
            return Center(child: Caption('IN CART', color: p.textSub));
          }
          final item = recent[i - 1];
          final fresh = i == 1 && _toast?.cartItemId == item.id;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fresh ? p.successSoft : p.card,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: fresh ? p.successBorder : p.cardBorder),
            ),
            child: Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: p.text),
                children: [
                  TextSpan(text: '${item.originalCurrency} ${item.originalPrice} '),
                  TextSpan(
                    text: '→ ${Fmt.rm(item.convertedPrice)}',
                    style: TextStyle(color: p.accent),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _toastCard(AppServices s, Palette p, _AddedToast toast) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(toast.key),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: const Cubic(0.2, 0.8, 0.2, 1),
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, -10 * (1 - t)), child: child),
      ),
      child: Material(
        color: p.isDark ? const Color(0xFF0B1330) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.successBorder),
        ),
        shadowColor: const Color(0x2E080E28),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [BoxShadow(color: Color(0x2E080E28), blurRadius: 32, offset: Offset(0, 12))],
          ),
          child: Row(
            children: [
              TintedIcon(icon: Icons.check_circle_outline, color: Brand.greenDark, background: p.successSoft, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Added to cart',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
                    ),
                    Text.rich(
                      TextSpan(
                        style: TextStyle(fontSize: 11, color: p.textSub),
                        children: [
                          TextSpan(text: '${toast.label} → '),
                          TextSpan(
                            text: Fmt.rm(toast.rm),
                            style: TextStyle(fontWeight: FontWeight.w700, color: p.accent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _undo(s),
                child: Text(
                  'Undo',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.textSub),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
