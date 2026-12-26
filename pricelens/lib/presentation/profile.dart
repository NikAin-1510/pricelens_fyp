import 'package:flutter/material.dart';

import '../data/currency_data.dart';
import '../services/app_services.dart';
import '../services/settings_service.dart';
import 'app_routes.dart';
import 'change_password.dart';
import 'help.dart';
import 'theme.dart';
import 'widgets.dart';

/// Profile page: the user's account and the app's settings.
///
/// * Account card, change password (accounts with a password) and log out.
/// * Home and foreign currency, GPS detection, live rates and dark mode.
/// * Accessibility options, the FAQ and history auto-clear.
///
/// Guests see a card asking them to log in, and only the settings that
/// work without an account.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return AppScaffold(
      tab: AppRoutes.profile,
      child: ListenableBuilder(
        listenable: Listenable.merge([s.auth, s.settings, s.rates, s.theme, s.history, s.location]),
        builder: (context, _) {
          final p = Palette.of(context);
          final guest = s.auth.isGuest;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppHeader(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: ScreenTitle(title: 'Profile'),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, kNavClearance),
                  children: [if (guest) _guestCard(p), if (!guest) _userCard(s, p), ..._settings(s, p, guest)],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _guestCard(Palette p) {
    return PLCard(
      color: p.soft,
      borderColor: p.softBorder,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFEAF1FE),
            ),
            child: const Text('👤', style: TextStyle(fontSize: 22)),
          ),
          const SizedBox(height: 12),
          Text(
            'Guest Mode',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.text),
          ),
          const SizedBox(height: 4),
          Text(
            'Scan history is not saved in guest mode. Log in to save your history and sync across devices.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: p.textSub, height: 1.6),
          ),
          const SizedBox(height: 16),
          GradientButton(
            label: 'Log In / Register',
            icon: Icons.login,
            onTap: () => AppRoutes.go(context, AppRoutes.auth),
          ),
        ],
      ),
    );
  }

  Widget _userCard(AppServices s, Palette p) {
    final user = s.auth.user!;
    return PLCard(
      color: p.soft,
      borderColor: p.softBorder,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Brand.violet, Brand.cyan],
              ),
            ),
            child: Text(
              user.initial,
              style: const TextStyle(fontSize: 20, color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            user.name,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.text),
          ),
          const SizedBox(height: 2),
          Text(user.email, style: TextStyle(fontSize: 11, color: p.textSub)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: const Color(0xFFEAF1FE), borderRadius: BorderRadius.circular(4)),
            child: Text(
              user.hasPassword ? 'Registered user ✓' : 'Signed in with Google ✓',
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w500, color: Brand.blue),
            ),
          ),
        ],
      ),
    );
  }

  /// Options for users with special needs.
  List<Widget> _accessibility(SettingsService settings, Palette p) {
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 4, 0),
        child: Row(
          children: [
            Icon(Icons.accessibility_new, size: 16, color: p.accent),
            const SizedBox(width: 6),
            Caption('ACCESSIBILITY', color: p.textSub),
          ],
        ),
      ),
      _SettingTile(
        leading: Icon(Icons.visibility_outlined, size: 17, color: p.accent),
        title: 'Visual impairment',
        subtitle: 'Bigger, bolder text with stronger contrast',
        trailing: PLToggle(value: settings.visionSupport, onChanged: (v) => settings.visionSupport = v),
      ),
      _SettingTile(
        leading: Icon(Icons.record_voice_over_outlined, size: 17, color: p.accent),
        title: 'Read scanned prices aloud',
        subtitle: 'Speaks each price and its value in ringgit',
        trailing: PLToggle(value: settings.readAloud, onChanged: (v) => settings.readAloud = v),
      ),
      _SettingTile(
        leading: Icon(Icons.font_download_outlined, size: 17, color: p.accent),
        title: 'Dyslexia-friendly font',
        subtitle: 'OpenDyslexic letters are easier to tell apart',
        trailing: PLToggle(value: settings.dyslexiaFont, onChanged: (v) => settings.dyslexiaFont = v),
      ),
      const SizedBox(height: 12),
    ];
  }

  List<Widget> _settings(AppServices s, Palette p, bool guest) {
    final settings = s.settings;
    final online = s.rates.online;

    PLDropdown<String> currencyPicker(
      String value,
      List<String> currencies,
      ValueChanged<String> onChanged, {
      bool flags = false,
    }) {
      return PLDropdown<String>(
        value: value,
        radius: 8,
        background: p.input,
        borderColor: p.cardBorder,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.accent),
        options: [for (final c in currencies) (c, flags ? '${s.rates.flagOf(c)} $c' : c)],
        onChanged: onChanged,
      );
    }

    return [
      // Google-only accounts have no PriceLens password; Google manages theirs.
      if (!guest && s.auth.user!.hasPassword)
        _SettingTile(
          leading: Icon(Icons.lock_outline, size: 17, color: p.accent),
          title: 'Change password',
          trailing: SizedBox(
            width: 80,
            child: _SmallButton(label: 'Change', onTap: () => showChangePassword(context)),
          ),
        ),
      _SettingTile(
        title: 'Home currency',
        trailing: currencyPicker(
          settings.homeCurrency,
          s.rates.allCurrencies,
          (c) => settings.homeCurrency = c,
          flags: true,
        ),
      ),
      _SettingTile(
        title: 'Detected Foreign currency',
        trailing: currencyPicker(
          settings.detectedCurrency,
          [
            for (final c in s.rates.allCurrencies)
              if (c != settings.homeCurrency || c == settings.detectedCurrency) c,
          ],
          s.location.pickManually,
          flags: true,
        ),
      ),
      _SettingTile(
        title: 'GPS currency detection',
        subtitle: _gpsStatus(s),
        trailing: PLToggle(value: settings.gps, onChanged: (v) => settings.gps = v),
      ),
      _SettingTile(
        leading: Icon(online ? Icons.wifi : Icons.wifi_off, size: 17, color: online ? p.accent : Brand.red),
        title: 'Live rates',
        // Tapping downloads the latest rates when there is a connection.
        trailing: GestureDetector(
          onTap: online ? s.rates.refresh : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: online
                  ? (p.isDark ? Brand.greenDark.withValues(alpha: 0.16) : p.successSoft)
                  : (p.isDark ? Brand.red.withValues(alpha: 0.16) : p.dangerSoft),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: online ? Brand.greenDark.withValues(alpha: 0.45) : Brand.red.withValues(alpha: 0.4),
                width: 0.6,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: online ? Brand.greenDark : Brand.red),
                ),
                const SizedBox(width: 6),
                Text(
                  s.rates.refreshing ? 'Updating…' : (s.rates.live ? 'Live' : (online ? 'Online' : 'Offline')),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: online ? Brand.greenDark : Brand.red,
                  ),
                ),
                if (online && !s.rates.refreshing) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.refresh, size: 13, color: Brand.greenDark),
                ],
              ],
            ),
          ),
        ),
      ),
      _SettingTile(
        title: 'Dark mode (Aurora)',
        trailing: PLToggle(value: s.theme.isDark, onChanged: (_) => s.theme.toggle()),
      ),
      ..._accessibility(settings, p),
      const FaqSection(),
      const SizedBox(height: 12),
      // History is only saved for logged-in users, so its settings are theirs only.
      if (!guest)
        _SettingTile(
          title: 'Auto-clear price checks',
          subtitle: 'Purchases stay, so trip budgets add up',
          trailing: PLToggle(value: settings.autoClear, onChanged: (v) => settings.autoClear = v),
          below: settings.autoClear
              ? Row(
                  children: [
                    for (final days in const [30, 60]) ...[
                      if (days != 30) const SizedBox(width: 8),
                      Expanded(
                        child: _SmallButton(
                          label: 'Clear after $days days',
                          selected: settings.retentionDays == days,
                          onTap: () => settings.retentionDays = days,
                        ),
                      ),
                    ],
                  ],
                )
              : null,
        ),
      _SettingTile(
        title: 'About PriceLens',
        trailing: Text('v1.0.2', style: TextStyle(fontSize: 11, color: p.textSub)),
      ),
      if (!guest)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinePillButton(
            label: 'Log Out',
            icon: Icons.logout,
            color: Brand.red,
            background: Brand.red.withValues(alpha: 0.1),
            borderColor: Brand.red.withValues(alpha: 0.2),
            onTap: () async {
              await s.auth.logout();
              if (mounted) AppRoutes.go(context, AppRoutes.auth);
            },
          ),
        ),
    ];
  }
}

/// Where GPS detection stands, e.g. "🇹🇭 Thailand · THB".
String _gpsStatus(AppServices s) {
  final settings = s.settings, location = s.location;
  if (!settings.gps) return 'Off · currency picked by hand';
  if (location.detecting) return 'Finding your location…';
  final country = location.country;
  if (country == null) return location.problem ?? 'Waiting for location';
  final name = '${CurrencyData.flagOfCountry(country)} ${CurrencyData.countryName(country)}';
  if (location.atHome) return '$name · home';
  return '$name · ${location.problem ?? settings.detectedCurrency}';
}

class _SettingTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget trailing;
  final Widget? below;

  const _SettingTile({required this.title, required this.trailing, this.subtitle, this.leading, this.below});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: PLCard(
        child: Column(
          children: [
            Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 8)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.text),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: TextStyle(fontSize: 10.5, color: p.textSub, height: 1.4)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing,
              ],
            ),
            if (below != null) ...[const SizedBox(height: 12), below!],
          ],
        ),
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool selected;

  const _SmallButton({required this.label, required this.onTap, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final color = selected ? p.accent : p.text;
    return Material(
      color: selected ? p.soft : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: selected ? p.accent : p.cardBorder, width: selected ? 1.5 : 0.8),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: color),
          ),
        ),
      ),
    );
  }
}
