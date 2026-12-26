import 'package:flutter/foundation.dart';

import '../data/user_store.dart';
import '../models/cart_item.dart';
import 'auth_service.dart';
import 'rates_service.dart';

/// Self-cashier cart with a running MYR total. Prices follow the live
/// rates until checkout.
///
/// A logged-in user's cart is saved in their account, so it is still there
/// after the app closes or on another phone. A guest's cart is kept until
/// the app closes, and moves into the account when they log in.
class CartService extends ChangeNotifier {
  final RatesService _rates;
  final AuthService _auth;
  final UserStore _store;
  List<CartItem> _items = [];
  int _counter = 0;
  String? _uid;

  CartService(this._rates, this._auth, this._store) {
    _rates.addListener(_reprice);
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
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
    _save(item);
    return item;
  }

  void remove(String id) {
    _items = _items.where((i) => i.id != id).toList();
    notifyListeners();
    _delete([id]);
  }

  void moveToTrip(String id, String tripId) {
    _items = [for (final i in _items) i.id == id ? i.copyWith(tripId: tripId) : i];
    notifyListeners();
    for (final i in _items) {
      if (i.id == id) _save(i);
    }
  }

  void clear() {
    final ids = [for (final i in _items) i.id];
    _items = [];
    notifyListeners();
    _delete(ids);
  }

  void _save(CartItem item) {
    final uid = _uid;
    if (uid != null) _store.saveCartItem(uid, item);
  }

  void _delete(List<String> ids) {
    final uid = _uid;
    if (uid != null && ids.isNotEmpty) _store.deleteCartItems(uid, ids);
  }

  /// Loads the account's cart on login (adding anything put in the cart
  /// before logging in) and empties it on logout.
  void _onAuthChanged() {
    final uid = _auth.user?.uid;
    if (uid == _uid) return;
    final wasGuest = _uid == null;
    _uid = uid;
    final store = _store;
    if (uid == null) {
      if (!wasGuest) {
        _items = [];
        notifyListeners();
      }
      return;
    }
    final fromGuest = wasGuest ? _items : const <CartItem>[];
    _items = [...fromGuest];
    notifyListeners();
    for (final i in fromGuest) {
      store.saveCartItem(uid, i);
    }
    store.cart(uid).then((saved) {
      if (uid != _uid) return;
      final here = {for (final i in _items) i.id};
      _items = [
        for (final i in saved)
          if (!here.contains(i.id)) _atLatestRate(i),
        ..._items,
      ];
      notifyListeners();
    });
  }

  /// Items whose price cannot be read keep the price they were added with.
  CartItem _atLatestRate(CartItem item) {
    if (item.amount <= 0) return item;
    return item.copyWith(convertedPrice: _rates.convertToMYR(item.amount, item.originalCurrency));
  }

  /// Follows the live rate on screen only; the saved items keep the price
  /// they were added with until something else about them changes.
  void _reprice() {
    if (_items.isEmpty) return;
    final before = totalMYR;
    _items = [for (final i in _items) _atLatestRate(i)];
    if (totalMYR != before) notifyListeners();
  }

  @override
  void dispose() {
    _rates.removeListener(_reprice);
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
