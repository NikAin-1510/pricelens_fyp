import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';
import 'widgets.dart';

/// YouTube link of the how-to video. The "Watch video tutorial" buttons on
/// the scanner guide and in the FAQ appear once this is filled in.
const String tutorialVideoUrl = '';

const List<(IconData, String, String)> _scanSteps = [
  (Icons.center_focus_strong_outlined, 'Aim', 'Point the camera at the price tag and fit the price inside the box.'),
  (
    Icons.pan_tool_outlined,
    'Hold steady',
    'Keep the phone still while the bar fills. The price is read twice to be sure.',
  ),
  (Icons.fact_check_outlined, 'Check', 'Check the price and currency. Tap the currency if it is wrong.'),
  (Icons.add_shopping_cart, 'Add or skip', 'Tap Add to Cart to keep it, or Skip to scan another price.'),
];

const List<(IconData, String)> _scanTips = [
  (Icons.bolt, 'Turn on Cashier Mode to add every price to the cart automatically.'),
  (Icons.keyboard_alt_outlined, 'Tag hard to read? Tap Enter manually and type the price.'),
  (Icons.wb_sunny_outlined, 'Use good light and avoid glare on shiny tags.'),
];

const List<(String, String)> _faqs = [
  (
    'How do I scan a price?',
    'Tap Scan, point the camera at the price tag and hold still until the bar fills. '
        'The price is shown in ringgit straight away. Tap the "i" on the scanner for a step-by-step guide.',
  ),
  (
    'The scanner cannot read my price tag. What can I do?',
    'Move closer so only the price fits inside the box, use better light and avoid glare. '
        'If it still does not work, tap Enter manually and type the price.',
  ),
  (
    'What is Cashier Mode?',
    'With Cashier Mode on, every price the camera reads is added to your cart automatically, '
        'so you can scan item after item without tapping.',
  ),
  (
    'Where do the exchange rates come from?',
    'Rates are Bank Negara Malaysia\'s official rates from OpenDOSM, updated at 9 am, 12 pm and 5 pm on '
        'working days. The app checks for new rates every 2 minutes and uses FXRatesAPI as a backup. '
        'The graph on Home shows how the rate has moved.',
  ),
  (
    'Does PriceLens work without internet?',
    'Yes. Scanning works offline and prices are converted with the last rates downloaded. '
        'Your records are saved to your account once you are back online.',
  ),
  (
    'How do I change the currency?',
    'PriceLens picks the currency of the country you are in using GPS. '
        'Tap the currency on Home to choose one yourself, and set your home currency here in Profile.',
  ),
  (
    'How does the trip budget work?',
    'Create a trip with a budget in Insights. Checkouts and manual expenses are taken from that budget; '
        'price checks are not, so you can compare prices freely.',
  ),
  (
    'Is my data saved in guest mode?',
    'No. Guests can scan and convert, but history, trips and the cart are only saved after you log in or register.',
  ),
  (
    'Why did I get an email after registering?',
    'It is a link to confirm your email address, so we know it really belongs to you.',
  ),
  (
    'How do I change my password?',
    'Go to Profile › Change password, enter your current password and then the new one twice. '
        'If you signed in with Google, your password is managed by your Google account instead.',
  ),
  (
    'Which accessibility options are there?',
    'In Profile › Accessibility you can turn on bigger, bolder text, prices read aloud '
        'and a dyslexia-friendly font.',
  ),
];

Future<void> _openVideo(BuildContext context) async {
  final opened = await launchUrl(Uri.parse(tutorialVideoUrl), mode: LaunchMode.externalApplication);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the video.')));
  }
}

class _VideoButton extends StatelessWidget {
  const _VideoButton();

  @override
  Widget build(BuildContext context) {
    return GradientButton(
      label: 'Watch video tutorial',
      icon: Icons.play_circle_outline,
      onTap: () => _openVideo(context),
    );
  }
}

/// Step-by-step guide to the scanner, opened from its "i" button.
Future<void> showScanGuide(BuildContext context) {
  return showPLSheet(
    context,
    draggable: true,
    builder: (context) {
      final p = Palette.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'How to scan a price',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text),
          ),
          const SizedBox(height: 16),
          for (final (i, (icon, title, text)) in _scanSteps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: Brand.fab),
                    child: Icon(icon, size: 18, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${i + 1}. $title',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.text),
                        ),
                        const SizedBox(height: 2),
                        Text(text, style: TextStyle(fontSize: 12, color: p.textSub, height: 1.4)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.softBorder, width: 0.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Caption('TIPS', color: p.textSub),
                for (final (icon, text) in _scanTips)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, size: 15, color: p.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(text, style: TextStyle(fontSize: 11.5, color: p.text, height: 1.4)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (tutorialVideoUrl.isNotEmpty) ...[const SizedBox(height: 16), const _VideoButton()],
        ],
      );
    },
  );
}

/// Questions new users often ask, shown in Profile.
class FaqSection extends StatelessWidget {
  const FaqSection({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 12),
          child: Row(
            children: [
              Icon(Icons.help_outline, size: 16, color: p.accent),
              const SizedBox(width: 6),
              Caption('HELP & FAQ', color: p.textSub),
            ],
          ),
        ),
        if (tutorialVideoUrl.isNotEmpty) ...[const _VideoButton(), const SizedBox(height: 12)],
        PLCard(
          padding: EdgeInsets.zero,
          child: Theme(
            // No divider lines above and below an opened question.
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: Column(
              children: [
                for (final (i, (question, answer)) in _faqs.indexed) ...[
                  if (i > 0) Divider(height: 1, color: p.divider),
                  ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    iconColor: p.accent,
                    collapsedIconColor: p.textSub,
                    title: Text(
                      question,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.text),
                    ),
                    children: [Text(answer, style: TextStyle(fontSize: 12, color: p.textSub, height: 1.5))],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
