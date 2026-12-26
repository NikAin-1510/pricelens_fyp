import 'package:flutter/material.dart';

import '../services/app_services.dart';
import 'formatters.dart';
import 'theme.dart';

/// Trip a cart item is paid from: its own, or the active trip if that one
/// was deleted.
String _tripOf(AppServices s, String tripId) => s.trips.byId(tripId) != null ? tripId : s.trips.activeTripId;

/// How far over its budget a trip will be once its cart items are paid.
/// Zero or less means the trip is still within budget.
double overBudgetBy(AppServices s, String tripId) {
  final trip = s.trips.byId(tripId);
  if (trip == null || trip.budget <= 0) return 0;
  final inCart = s.cart.items
      .where((i) => _tripOf(s, i.tripId) == tripId)
      .fold(0.0, (sum, i) => sum + i.convertedPrice);
  return s.history.spentOn(tripId) + inCart - trip.budget;
}

/// Before checkout: when the cart takes any trip over its budget, asks
/// whether to go ahead. Returns true to continue to checkout, false when the
/// user goes back to the cart to remove items.
Future<bool> confirmCheckoutOverBudget(BuildContext context, AppServices s) async {
  final over = [
    for (final tripId in {for (final i in s.cart.items) _tripOf(s, i.tripId)})
      if (overBudgetBy(s, tripId) > 0) (trip: s.trips.byId(tripId)!, by: overBudgetBy(s, tripId)),
  ];
  if (over.isEmpty) return true;

  final goAhead = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded, color: Brand.red, size: 36),
      title: const Text('Likely over budget'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Checking out this cart will go over budget:'),
          const SizedBox(height: 10),
          for (final o in over)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• ${o.trip.name}: ${Fmt.rm(o.by)} over the RM ${Fmt.wholeNumber(o.trip.budget)} budget',
                style: const TextStyle(fontWeight: FontWeight.w600, color: Brand.red),
              ),
            ),
          const SizedBox(height: 10),
          const Text('You can remove some items first, or check out anyway.'),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Review cart')),
        TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Check out anyway')),
      ],
    ),
  );
  return goAhead ?? false;
}
