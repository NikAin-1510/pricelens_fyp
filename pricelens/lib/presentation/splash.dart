import 'dart:async';

import 'package:flutter/material.dart';

import '../services/app_services.dart';
import 'app_routes.dart';
import 'theme.dart';
import 'widgets.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _left = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_left) return;
    _left = true;
    final auth = AppServices.of(context).auth;
    // Show the logo for a moment while the saved login is restored.
    Future.wait([
      Future<void>.delayed(const Duration(milliseconds: 2000)),
      auth.ready.timeout(const Duration(seconds: 6), onTimeout: () {}),
    ]).then((_) {
      if (!mounted) return;
      // Whoever logged in last goes straight Home; others log in or continue as a guest.
      AppRoutes.go(context, auth.isGuest ? AppRoutes.auth : AppRoutes.home);
    });
  }

  @override
  Widget build(BuildContext context) {
    const faint = Color(0xFF3A5A8A);
    return AppScaffold(
      forceDark: true,
      showNav: false,
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const PriceLensWordmark(width: 272),
                const SizedBox(height: 32),
                const Text('Scan prices · Convert instantly', style: TextStyle(fontSize: 13, color: Color(0xFF4A6899))),
                const SizedBox(height: 48),
                Opacity(
                  opacity: 0.8,
                  child: Container(
                    width: 180,
                    height: 3,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: LinearGradient(colors: [Brand.violet, Brand.cyan, Brand.green]),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Brand.cyan,
                        backgroundColor: Brand.cyan.withValues(alpha: 0.2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text('Loading…', style: TextStyle(fontSize: 11, color: faint)),
                  ],
                ),
              ],
            ),
          ),
          const Positioned(
            left: 0,
            right: 0,
            bottom: 40,
            child: Text(
              'Your travel price companion',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: faint),
            ),
          ),
        ],
      ),
    );
  }
}
