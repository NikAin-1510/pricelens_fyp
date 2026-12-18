import 'package:flutter/material.dart';

import 'auth.dart';
import 'cart.dart';
import 'history.dart';
import 'home.dart';
import 'insights.dart';
import 'manual_input.dart';
import 'profile.dart';
import 'scan.dart';
import 'splash.dart';

/// Route table + navigation rules:
/// tabs reset the stack, other screens are pushed, and going to a screen
/// that is already open pops back to it instead of stacking a duplicate.
class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String home = '/home';
  static const String scan = '/scan';
  static const String manualInput = '/manual-input';
  static const String cart = '/cart';
  static const String history = '/history';
  static const String insights = '/insights';
  static const String account = '/account';
  static const String auth = '/auth';

  static const Set<String> tabs = {home, insights, history, account};

  static final RouteStackObserver observer = RouteStackObserver();

  /// Lets screens react when another screen covers them (see ScanScreen).
  static final RouteObserver<ModalRoute<void>> routeAware = RouteObserver<ModalRoute<void>>();

  static final Map<String, WidgetBuilder> _screens = {
    splash: (_) => const SplashScreen(),
    home: (_) => const HomeScreen(),
    scan: (_) => const ScanScreen(),
    manualInput: (_) => const ManualInputScreen(),
    cart: (_) => const CartScreen(),
    history: (_) => const HistoryScreen(),
    insights: (_) => const InsightsScreen(),
    account: (_) => const ProfileScreen(),
    auth: (_) => const AuthScreen(),
  };

  static Route<void> onGenerateRoute(RouteSettings settings) {
    final builder = _screens[settings.name] ?? _screens[home]!;
    final instant = tabs.contains(settings.name) || settings.name == splash;
    return PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: instant ? Duration.zero : const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (context, _, _) => builder(context),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
    );
  }

  static void go(BuildContext context, String route) => goWith(Navigator.of(context), route);

  static void goWith(NavigatorState navigator, String route) {
    if (tabs.contains(route)) {
      if (observer.stack.length == 1 && observer.stack.last == route) return;
      navigator.pushNamedAndRemoveUntil(route, (_) => false);
    } else if (observer.stack.contains(route)) {
      navigator.popUntil(ModalRoute.withName(route));
    } else {
      navigator.pushNamed(route);
    }
  }

  /// Back arrow: pop, or fall back to Home when there is nothing to pop.
  static void back(BuildContext context) {
    final navigator = Navigator.of(context);
    navigator.canPop() ? navigator.pop() : go(context, home);
  }
}

/// Tracks the names of the routes currently on the navigator stack.
class RouteStackObserver extends NavigatorObserver {
  final List<String> stack = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _drop(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _drop(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _drop(oldRoute);
    if (newRoute != null) _add(newRoute);
  }

  void _add(Route<dynamic> route) {
    final name = route.settings.name;
    if (route is PageRoute && name != null) stack.add(name);
  }

  void _drop(Route<dynamic> route) {
    final name = route.settings.name;
    if (route is PageRoute && name != null) {
      final i = stack.lastIndexOf(name);
      if (i >= 0) stack.removeAt(i);
    }
  }
}
