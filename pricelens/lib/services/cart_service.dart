import 'package:flutter/foundation.dart';

import '../models/cart_item.dart';
import 'rates_service.dart';

/// Self-cashier cart with a running MYR total. Prices follow the live
/// rates until checkout.
class CartService extends ChangeNotifier {
  final RatesService _rates;
  List<CartItem> _items = [];
  int _counter = 0;

  CartService(this._rates) {
    _rates.addListener(_reprice);
  }

  /// Oldest first.
  List<CartItem> get items => List.unmodifiable(_items);
  int get count => _items.length;
  bool get isEmpty => _items.isEmpty;
  double get totalMYR => _items.fold(0.0, (sum, i) => sum + i.convertedPrice);

  CartItem add({
    required String originalPrice,
    required String originalCurrency,
    required double convertedPrice,
    required String tripId,
  }) {
    _counter++;
    final item = _atLatestRate(
      CartItem(
        id: 'item-$_counter-${DateTime.now().millisecondsSinceEpoch}',
        originalPrice: originalPrice,
        originalCurrency: originalCurrency,
        convertedPrice: convertedPrice,
        tripId: tripId,
        timestamp: DateTime.now(),
      ),
    );
    _items = [..._items, item];
    notifyListeners();
    return item;
  }

  void remove(String id) {
    _items = _items.where((i) => i.id != id).toList();
    notifyListeners();
  }

  void moveToTrip(String id, String tripId) {
    _items = [for (final i in _items) i.id == id ? i.copyWith(tripId: tripId) : i];
    notifyListeners();
  }

  void clear() {
    _items = [];
    notifyListeners();
  }

  /// Items whose price cannot be read keep the price they were added with.
  CartItem _atLatestRate(CartItem item) {
    if (item.amount <= 0) return item;
    return item.copyWith(convertedPrice: _rates.convertToMYR(item.amount, item.originalCurrency));
  }

  void _reprice() {
    if (_items.isEmpty) return;
    final before = totalMYR;
    _items = [for (final i in _items) _atLatestRate(i)];
    if (totalMYR != before) notifyListeners();
  }

  @override
  void dispose() {
    _rates.removeListener(_reprice);
    super.dispose();
  }
}
