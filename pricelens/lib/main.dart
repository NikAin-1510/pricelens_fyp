import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'presentation/accessibility.dart';
import 'presentation/app_routes.dart';
import 'presentation/theme.dart';
import 'services/app_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Keep a copy of the user's data on the device so it works offline.
  if (kIsWeb) FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
  runApp(PriceLensApp(services: AppServices()));
}

/// Root widget: owns the services and wires theme + routes.
class PriceLensApp extends StatefulWidget {
  final AppServices services;

  const PriceLensApp({super.key, required this.services});

  @override
  State<PriceLensApp> createState() => _PriceLensAppState();
}

class _PriceLensAppState extends State<PriceLensApp> {
  AppServices get _services => widget.services;

  /// Rates are only downloaded while the app is on screen.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _services.rates.pause, onShow: _services.rates.resume);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _services.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _services.settings;
    return AppServicesScope(
      services: _services,
      child: ListenableBuilder(
        listenable: Listenable.merge([_services.theme, settings]),
        builder: (context, _) {
          final font = settings.dyslexiaFont ? AccessibilityLayer.dyslexiaFont : null;
          Brand.colorSafe = settings.colorBlindSafe;
          return MaterialApp(
            title: 'PriceLens',
            debugShowCheckedModeBanner: false,
            theme: Brand.theme(Brightness.light, fontFamily: font),
            darkTheme: Brand.theme(Brightness.dark, fontFamily: font),
            themeMode: _services.theme.isDark ? ThemeMode.dark : ThemeMode.light,
            initialRoute: AppRoutes.splash,
            onGenerateRoute: AppRoutes.onGenerateRoute,
            navigatorObservers: [AppRoutes.observer, AppRoutes.routeAware],
            builder: (context, child) => AccessibilityLayer(settings: settings, child: child!),
          );
        },
      ),
    );
  }
}
