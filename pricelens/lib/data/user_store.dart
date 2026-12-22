import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/cart_item.dart';
import '../models/checkout.dart';
import '../models/exchange_rate.dart';
import '../models/history_record.dart';
import '../models/shop.dart';
import '../models/trip.dart';

/// Per-account data: profile, trips and history. The app uses
/// [FirestoreUserStore]; tests use an in-memory version.
///
/// Writes return straight away. Firestore keeps them on the device and
/// uploads them when there is a connection.
abstract class UserStore {
  Future<Map<String, Object?>?> profile(String uid);

  void saveProfile(String uid, Map<String, Object?> fields);

  /// Trips, oldest first. Only emits an empty list once the server has
  /// confirmed there are none.
  Stream<List<Trip>> trips(String uid);

  void saveTrip(String uid, Trip trip);

  void deleteTrip(String uid, String tripId);

  /// Totals shown on a trip (spent, purchases, scans, last activity), kept
  /// on the trip so it can be read without going through its history.
  void saveTripSummary(String uid, String tripId, Map<String, Object?> summary);

  /// Items waiting in the cart, so it is still there after the app closes.
  Future<List<CartItem>> cart(String uid);

  void saveCartItem(String uid, CartItem item);

  void deleteCartItems(String uid, Iterable<String> ids);

  /// History, newest first.
  Stream<List<HistoryRecord>> history(String uid);

  void saveRecord(String uid, HistoryRecord record);

  void deleteRecords(String uid, Iterable<String> ids);

  void saveShop(String uid, Shop shop);

  void saveCheckout(String uid, Checkout checkout);

  /// Deletes a trip's shops and checkouts.
  void deleteTripData(String uid, String tripId);

  /// Rates are shared by every account.
  void saveRate(ExchangeRate rate);
}

/// Cloud Firestore layout:
///   users/{uid}                  name, email, homeCurrency, activeTripId
///   users/{uid}/trips/{id}       one trip, its budget and its totals
///   users/{uid}/cart/{id}        an item waiting in the cart
///   users/{uid}/shops/{id}       a shop visited on a trip
///   users/{uid}/checkouts/{id}   a confirmed cart and its items
///   users/{uid}/history/{id}     one conversion or purchase
///   exchangeRates/{id}           a day's rate used by saved records
class FirestoreUserStore implements UserStore {
  final FirebaseFirestore _db;

  FirestoreUserStore({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _user(String uid) => _db.collection('users').doc(uid);

  @override
  Future<Map<String, Object?>?> profile(String uid) async {
    try {
      return (await _user(uid).get()).data();
    } catch (_) {
      return null; // Offline with nothing cached yet.
    }
  }

  @override
  void saveProfile(String uid, Map<String, Object?> fields) =>
      _send(_user(uid).set({...fields, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true)));

  @override
  Stream<List<Trip>> trips(String uid) => _user(uid)
      .collection('trips')
      .orderBy('startedAt')
      .snapshots()
      .where((s) => s.docs.isNotEmpty || !s.metadata.isFromCache)
      .map((s) => [for (final d in s.docs) TripMap.fromMap(d.id, _dates(d.data()))]);

  @override
  void saveTrip(String uid, Trip trip) =>
      _send(_user(uid).collection('trips').doc(trip.id).set(trip.toMap(), SetOptions(merge: true)));

  @override
  void deleteTrip(String uid, String tripId) => _send(_user(uid).collection('trips').doc(tripId).delete());

  @override
  void saveTripSummary(String uid, String tripId, Map<String, Object?> summary) =>
      // update() fails instead of bringing back a trip that was deleted.
      _send(_user(uid).collection('trips').doc(tripId).update(summary));

  @override
  Future<List<CartItem>> cart(String uid) async {
    try {
      final found = await _user(uid).collection('cart').orderBy('timestamp').get();
      return [for (final d in found.docs) CartItemMap.fromMap(d.id, _dates(d.data()))];
    } catch (e) {
      _log(e);
      return const [];
    }
  }

  @override
  void saveCartItem(String uid, CartItem item) => _send(_user(uid).collection('cart').doc(item.id).set(item.toMap()));

  @override
  void deleteCartItems(String uid, Iterable<String> ids) {
    final list = ids.toList();
    for (var i = 0; i < list.length; i += 500) {
      final batch = _db.batch();
      for (final id in list.skip(i).take(500)) {
        batch.delete(_user(uid).collection('cart').doc(id));
      }
      _send(batch.commit());
    }
  }

  @override
  Stream<List<HistoryRecord>> history(String uid) => _user(uid)
      .collection('history')
      .orderBy('timestamp', descending: true)
      .snapshots()
      .map((s) => [for (final d in s.docs) HistoryRecordMap.fromMap(d.id, _dates(d.data()))]);

  @override
  void saveRecord(String uid, HistoryRecord record) =>
      _send(_user(uid).collection('history').doc(record.id).set(record.toMap()));

  @override
  void deleteRecords(String uid, Iterable<String> ids) {
    final list = ids.toList();
    // A batch holds at most 500 writes.
    for (var i = 0; i < list.length; i += 500) {
      final batch = _db.batch();
      for (final id in list.skip(i).take(500)) {
        batch.delete(_user(uid).collection('history').doc(id));
      }
      _send(batch.commit());
    }
  }

  @override
  void saveShop(String uid, Shop shop) =>
      _send(_user(uid).collection('shops').doc(shop.id).set(shop.toMap(), SetOptions(merge: true)));

  @override
  void saveCheckout(String uid, Checkout checkout) =>
      _send(_user(uid).collection('checkouts').doc(checkout.id).set(checkout.toMap()));

  @override
  void deleteTripData(String uid, String tripId) {
    for (final name in ['shops', 'checkouts']) {
      _send(
        _user(uid).collection(name).where('tripId', isEqualTo: tripId).get().then((found) {
          final batch = _db.batch();
          for (final d in found.docs.take(500)) {
            batch.delete(d.reference);
          }
          return batch.commit();
        }),
      );
    }
  }

  @override
  void saveRate(ExchangeRate rate) =>
      _send(_db.collection('exchangeRates').doc(rate.id).set(rate.toMap(), SetOptions(merge: true)));

  /// Firestore stores dates as [Timestamp]; the models use [DateTime].
  static Map<String, Object?> _dates(Map<String, dynamic> data) => {
    for (final e in data.entries) e.key: e.value is Timestamp ? (e.value as Timestamp).toDate() : e.value,
  };

  /// The write is already saved on the device; the upload finishes later.
  /// A rejected write (for example by the security rules) is reported in
  /// debug builds so it does not go unnoticed.
  static void _send(Future<void> write) => unawaited(write.catchError(_log));

  static void _log(Object error) {
    if (kDebugMode) debugPrint('[firestore] $error');
  }
}
