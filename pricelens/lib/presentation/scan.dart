import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/detected_price.dart';
import '../models/history_record.dart';
import '../services/app_services.dart';
import '../services/speech_service.dart';
import 'app_routes.dart';
import 'formatters.dart';
import 'help.dart';
import 'theme.dart';
import 'widgets.dart';

enum _ScanState { scanning, detected, addedFlash }

/// Size of the scan frame.
const Size _kFrameSize = Size(290, 165);

/// Scan page: reads price tags with the camera and converts them.
///
/// [ScanService] reads text from the live camera picture. A price is
/// accepted once it is read the same way twice in a row (the progress bar).
///
/// * Normal mode: shows the price in ringgit and lets the user add it to
///   the cart or skip it.
/// * Cashier mode: every price found goes straight into the cart, then
///   scanning carries on.
///
/// Scanning pauses while another screen (cart, manual input) is on top,
/// and the camera is let go when the app goes to the background.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> with TickerProviderStateMixin, RouteAware, WidgetsBindingObserver {
  static const Color _faint = Color(0xFF3A5880);
  static const Color _chipBg = Color(0x73000000);

  /// How many times in a row the same price must be read before it is accepted.
  static const int _readsToConfirm = 2;

  /// Frames without a handled price before it may be picked up again.
  static const int _framesToForget = 3;

  /// Misreads tolerated before the reading starts over.
  static const int _maxMisses = 1;

  /// 0 → 1 while a price is being confirmed.
  late final AnimationController _progress = AnimationController(vsync: this);

  final GlobalKey _frameKey = GlobalKey();
  final GlobalKey _cameraKey = GlobalKey();

  bool _cashierMode = false;
  _ScanState _state = _ScanState.scanning;
  DetectedPrice? _detected;

  /// The detected price in MYR at the latest rate.
  double get _converted {
    final d = _detected;
    return d == null ? 0 : _s.rates.convertToMYR(d.amount, d.currency);
  }

  /// The price currently being confirmed, and how the confirmation is going.
  DetectedPrice? _candidate;
  int _reads = 0;
  int _misses = 0;
  Timer? _flashTimer;

  /// A price the user has already dealt with (added or dismissed). It is
  /// ignored until the camera moves off it, so the same tag isn't picked up
  /// again straight away.
  DetectedPrice? _handled;
  int _framesAway = 0;

  /// How far the result sheet has been dragged down, and whether a finger is on it.
  double _sheetDrag = 0;
  bool _sheetDragging = false;

  /// Why the camera could not be opened, if it could not.
  String? _cameraError;

  late AppServices _s;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _s = AppServices.of(context);
    _s.scanner.frame.removeListener(_onFrame);
    _s.scanner.frame.addListener(_onFrame);
    final route = ModalRoute.of(context);
    if (route != null) AppRoutes.routeAware.subscribe(this, route);
  }

  @override
  void didPushNext() => _pause();

  @override
  void didPopNext() => _startScan();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pause();
      _s.scanner.stop();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed) {
      _openCamera();
    }
  }

  Future<void> _openCamera() async {
    try {
      await _s.scanner.start();
      _cameraError = null;
    } on CameraException catch (e) {
      _cameraError = e.code.contains('AccessDenied')
          ? 'Camera permission is off. Allow it in Settings, or enter the price manually.'
          : 'Camera unavailable. Enter the price manually.';
    } catch (_) {
      _cameraError = 'Camera unavailable on this device. Enter the price manually.';
    }
    if (!mounted) return;
    setState(() {});
    // Don't restart over a result the user is still looking at.
    if ((ModalRoute.of(context)?.isCurrent ?? true) && _state == _ScanState.scanning) _startScan();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppRoutes.routeAware.unsubscribe(this);
    _pause();
    _s.scanner.frame.removeListener(_onFrame);
    _s.scanner.stop();
    _progress.dispose();
    super.dispose();
  }

  /// Stops reading the camera feed and forgets the price being confirmed.
  void _pause() {
    _s.scanner.reading = false;
    _flashTimer?.cancel();
    _resetCandidate();
  }

  void _resetCandidate() {
    _candidate = null;
    _reads = 0;
    _misses = 0;
    _progress.value = 0;
  }

  /// Goes back to scanning after the user dealt with the detected price.
  void _scanNext() {
    _handled = _detected;
    _framesAway = 0;
    _startScan();
  }

  void _startScan() {
    if (!mounted) return;
    _flashTimer?.cancel();
    setState(() {
      _state = _ScanState.scanning;
      _detected = null;
      _sheetDrag = 0;
      _sheetDragging = false;
      _resetCandidate();
    });
    _s.scanner.fallbackCurrency = _s.settings.detectedCurrency;
    _s.scanner.readArea = null; // worked out again from the current layout
    _s.scanner.reading = true;
  }

  /// Tells the scanner which part of the camera picture is inside the scan
  /// box (plus a small margin), so only text the user aimed at is read.
  void _updateReadArea() {
    final frameBox = _frameKey.currentContext?.findRenderObject() as RenderBox?;
    final cameraBox = _cameraKey.currentContext?.findRenderObject() as RenderBox?;
    final preview = _s.scanner.camera?.value.previewSize;
    if (frameBox == null || cameraBox == null || preview == null || !frameBox.hasSize || !cameraBox.hasSize) return;

    // The picture is shown upright and scaled to cover the camera area (see _CameraBackground).
    final picture = Size(preview.height, preview.width);
    final view = cameraBox.size;
    final scale = math.max(view.width / picture.width, view.height / picture.height);
    final shown = Offset((view.width - picture.width * scale) / 2, (view.height - picture.height * scale) / 2);

    final topLeft = cameraBox.globalToLocal(frameBox.localToGlobal(Offset.zero));
    final frame = (topLeft & frameBox.size).inflate(frameBox.size.shortestSide * 0.15);
    _s.scanner.readArea = Rect.fromLTRB(
      (frame.left - shown.dx) / scale / picture.width,
      (frame.top - shown.dy) / scale / picture.height,
      (frame.right - shown.dx) / scale / picture.width,
      (frame.bottom - shown.dy) / scale / picture.height,
    );
  }

  /// Called for every camera frame the scanner has read.
  void _onFrame() {
    final frame = _s.scanner.frame.value;
    if (!mounted || frame == null || _state != _ScanState.scanning) return;
    if (_s.scanner.readArea == null) _updateReadArea();
    var price = frame.price;
    if (_handled != null) {
      if (price != null && price.sameAs(_handled)) {
        _framesAway = 0;
        price = null;
      } else if (++_framesAway >= _framesToForget) {
        _handled = null;
      }
    }

    if (price != null && price.sameAs(_candidate)) {
      _reads++;
      _misses = 0;
    } else if (_candidate != null && ++_misses <= _maxMisses) {
      return; // a blurry frame or two doesn't cancel the reading
    } else {
      final hadCandidate = _candidate != null;
      _resetCandidate();
      if (price != null) {
        _candidate = price;
        _reads = 1;
      }
      if (hadCandidate || price != null) setState(() {});
    }
    if (_candidate == null) return;

    if (_reads >= _readsToConfirm) {
      _onDetected(_candidate!);
    } else {
      _progress.animateTo(_reads / _readsToConfirm, duration: const Duration(milliseconds: 120));
    }
  }

  void _onDetected(DetectedPrice price) {
    _s.scanner.reading = false;
    _resetCandidate();
    _detected = price;
    // A short vibration tells the user a price was found without looking.
    HapticFeedback.mediumImpact();
    if (_s.settings.readAloud) _speakDetected();
    if (_cashierMode) {
      _addDetectedToCart();
      _handled = price;
      _framesAway = 0;
      setState(() => _state = _ScanState.addedFlash);
      _flashTimer = Timer(const Duration(milliseconds: 1400), _startScan);
    } else {
      setState(() => _state = _ScanState.detected);
    }
  }

  void _speakDetected() {
    final d = _detected;
    if (d == null) return;
    _s.speech.speak(
      SpeechService.phrase(amount: d.originalPrice, currencyName: _s.rates.nameOf(d.currency), myr: _converted),
    );
  }

  /// Adds the detected price to the cart (active trip) and logs a price check.
  void _addDetectedToCart() {
    final d = _detected!;
    _s.cart.add(
      originalPrice: d.originalPrice,
      originalCurrency: d.currency,
      convertedPrice: _converted,
      tripId: _s.trips.activeTripId,
    );
    _s.history.add(
      from: '${_s.rates.symbolOf(d.currency)} ${d.originalPrice}',
      fromCurrency: d.currency,
      toMYR: _converted,
      country: _s.rates.countryOf(d.currency),
      kind: RecordKind.price,
    );
  }

  void _changeDetectedCurrency(String currency) {
    final d = _detected;
    if (d == null) return;
    setState(() {
      _detected = DetectedPrice(originalPrice: d.originalPrice, currency: currency);
    });
  }

  void _setCashierMode(bool on) {
    _cashierMode = on;
    _handled = null;
    _startScan();
  }

  @override
  Widget build(BuildContext context) {
    final found = _state != _ScanState.scanning;
    final camera = _s.scanner.camera;
    final reading = _state == _ScanState.scanning && _candidate != null;
    return AppScaffold(
      forceDark: true,
      showNav: false,
      background: camera == null ? null : _CameraBackground(camera, key: _cameraKey),
      // Light dimming over the live camera; heavier over the fallback aurora.
      tint: camera == null ? const Color(0xC7071A1C) : const Color(0x4D071A1C),
      child: Theme(
        data: Brand.theme(Brightness.dark),
        child: ListenableBuilder(
          listenable: Listenable.merge([_s.cart, _s.trips, _s.settings, _s.rates]),
          builder: (context, _) => Stack(
            children: [
              Column(
                children: [
                  _header(),
                  _modePill(),
                  const SizedBox(height: 10),
                  _modeButtons(),
                  if (_cashierMode) ...[const SizedBox(height: 10), _tripPicker()],
                  const SizedBox(height: 10),
                  _statusPill(),
                ],
              ),
              Center(
                child: Transform.translate(offset: const Offset(0, -20), child: _frame(found)),
              ),
              if (_state == _ScanState.scanning && _candidate == null && camera != null)
                Center(
                  child: Transform.translate(offset: Offset(0, _kFrameSize.height / 2 + 16), child: _aimHint()),
                ),
              if (reading) Positioned(left: 48, right: 48, bottom: 180, child: _progressBar()),
              if (_cashierMode && _s.cart.count > 0 && _state == _ScanState.scanning)
                Positioned(left: 0, right: 0, bottom: 130, child: Center(child: _cartCountPill())),
              if (!_cashierMode && _state == _ScanState.detected && _detected != null)
                Positioned(left: 0, right: 0, bottom: 0, child: _resultSheet()),
            ],
          ),
        ),
      ),
    );
  }

  /// Pauses scanning while the how-to guide is open.
  Future<void> _showGuide() async {
    _s.scanner.reading = false;
    await showScanGuide(context);
    if (mounted && _state == _ScanState.scanning) _s.scanner.reading = true;
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Row(
        children: [
          CircleIconButton(
            icon: Icons.arrow_back,
            size: 40,
            background: const Color(0x8C000000),
            color: Colors.white,
            onTap: () => AppRoutes.back(context),
          ),
          const Spacer(),
          const PriceLensLogo(size: 18),
          const Spacer(),
          CircleIconButton(
            icon: Icons.info_outline,
            size: 40,
            background: const Color(0x8C000000),
            color: Colors.white,
            onTap: _showGuide,
          ),
          const SizedBox(width: 8),
          Stack(
            clipBehavior: Clip.none,
            children: [
              CircleIconButton(
                icon: Icons.shopping_cart_outlined,
                size: 40,
                background: const Color(0x8C000000),
                color: Colors.white,
                onTap: () => AppRoutes.go(context, AppRoutes.cart),
              ),
              if (_s.cart.count > 0) Positioned(top: -4, right: -4, child: CountBadge(count: _s.cart.count, size: 18)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _modePill() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0x8C000000), borderRadius: BorderRadius.circular(99)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(gradient: Brand.button, borderRadius: BorderRadius.circular(99)),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.photo_camera_outlined, size: 14, color: Colors.white),
            SizedBox(width: 8),
            Text(
              'Price Tag',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeButtons() {
    Widget chip({required IconData icon, required String label, required VoidCallback onTap, bool on = false}) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: on ? Brand.violet.withValues(alpha: 0.25) : _chipBg,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: on ? Brand.violet.withValues(alpha: 0.6) : Colors.white.withValues(alpha: 0.1)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: on ? Brand.cyan : Colors.white.withValues(alpha: 0.45)),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: on ? Brand.cyan : Colors.white.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        chip(
          icon: _cashierMode ? Icons.bolt : Icons.bolt_outlined,
          label: 'Cashier Mode ${_cashierMode ? 'ON' : 'OFF'}',
          on: _cashierMode,
          onTap: () => _setCashierMode(!_cashierMode),
        ),
        const SizedBox(width: 8),
        chip(
          icon: Icons.keyboard_alt_outlined,
          label: 'Enter manually',
          onTap: () => AppRoutes.go(context, AppRoutes.manualInput),
        ),
      ],
    );
  }

  Widget _tripPicker() {
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: Brand.violet.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Brand.violet.withValues(alpha: 0.4), width: 0.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Adding to', style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.6))),
          PLDropdown<String>(
            value: _s.trips.activeTripId,
            options: [for (final t in _s.trips.trips) (t.id, t.name)],
            onChanged: _s.trips.setActiveTrip,
            background: Colors.transparent,
            borderColor: Colors.transparent,
            menuColor: const Color(0xFF0C1430),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Brand.cyan),
          ),
        ],
      ),
    );
  }

  Widget _statusPill() {
    final text = switch (_state) {
      _ScanState.addedFlash => '✓ Added! Scanning next…',
      _ScanState.detected => 'Price detected!',
      _ScanState.scanning =>
        _cameraError ??
            (_s.scanner.camera == null
                ? 'Starting camera…'
                : _candidate != null
                ? 'Reading price… hold steady'
                : 'Looking for a price…'),
    };
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(color: const Color(0x80000000), borderRadius: BorderRadius.circular(20)),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: Colors.white),
      ),
    );
  }

  /// Tells the user what to do while nothing has been read yet.
  Widget _aimHint() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(14)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.center_focus_strong_outlined, size: 16, color: Brand.cyan),
              const SizedBox(width: 8),
              const Text(
                'Point the camera at a price tag',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text('Fit the price inside the box', style: TextStyle(fontSize: 11, color: Colors.white70)),
        ],
      ),
    );
  }

  Widget _frame(bool found) {
    return SizedBox(
      key: _frameKey,
      width: _kFrameSize.width,
      height: _kFrameSize.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: found ? Brand.green.withValues(alpha: 0.08) : Colors.transparent,
                border: Border.all(
                  width: 2,
                  color: found ? Brand.green.withValues(alpha: 0.7) : Brand.cyan.withValues(alpha: 0.5),
                ),
                boxShadow: [
                  BoxShadow(
                    color: found ? Brand.green.withValues(alpha: 0.3) : Brand.cyan.withValues(alpha: 0.15),
                    blurRadius: found ? 20 : 12,
                  ),
                ],
              ),
            ),
          ),
          const Positioned(left: -2, top: -2, right: -2, bottom: -2, child: CustomPaint(painter: _CornerPainter())),
          if (found)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Brand.green.withValues(alpha: 0.2)),
                    child: Icon(Icons.check, color: Brand.green, size: 26),
                  ),
                  if (_state == _ScanState.addedFlash) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0x99000000),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        Fmt.rm(_converted),
                        style: TextStyle(fontSize: 11, color: Brand.cyan, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _progressBar() {
    return AnimatedBuilder(
      animation: _progress,
      builder: (_, _) => Column(
        children: [
          Row(
            children: [
              Icon(Icons.document_scanner_outlined, size: 14, color: Brand.cyan),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Reading ${_candidate == null ? '' : '${_s.rates.symbolOf(_candidate!.currency)} ${_candidate!.originalPrice}'}…',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: Brand.cyan),
                ),
              ),
              Text('${(_progress.value * 100).round()}%', style: const TextStyle(fontSize: 11, color: _faint)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: Container(
              height: 3,
              color: Brand.cyan.withValues(alpha: 0.15),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: _progress.value,
                child: Container(
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [Brand.violet, Brand.cyan])),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartCountPill() {
    final n = _s.cart.count;
    return GestureDetector(
      onTap: () => AppRoutes.go(context, AppRoutes.cart),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xD9080E28),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Brand.violet.withValues(alpha: 0.3), width: 0.6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shopping_cart_outlined, size: 13, color: Brand.cyan),
            const SizedBox(width: 8),
            Text(
              '${Fmt.plural(n, 'item')} in cart',
              style: TextStyle(fontSize: 11, color: Brand.cyan, fontWeight: FontWeight.w500),
            ),
            const SizedBox(width: 8),
            Text('View →', style: TextStyle(fontSize: 10, color: Brand.cyan)),
          ],
        ),
      ),
    );
  }

  Widget _resultSheet() {
    final d = _detected!;
    final symbol = _s.rates.symbolOf(d.currency);
    final name = _s.rates.nameOf(d.currency);
    // Pull the sheet down to dismiss it and keep scanning.
    return GestureDetector(
      onVerticalDragStart: (_) => setState(() => _sheetDragging = true),
      onVerticalDragUpdate: (drag) => setState(() => _sheetDrag = (_sheetDrag + drag.delta.dy).clamp(0, 600)),
      onVerticalDragEnd: (drag) {
        if (_sheetDrag > 110 || (drag.primaryVelocity ?? 0) > 700) {
          _scanNext();
        } else {
          setState(() {
            _sheetDrag = 0;
            _sheetDragging = false;
          });
        }
      },
      child: AnimatedContainer(
        duration: _sheetDragging ? Duration.zero : const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _sheetDrag, 0),
        child: _resultSheetBody(d, symbol, name),
      ),
    );
  }

  Widget _resultSheetBody(DetectedPrice d, String symbol, String name) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
      decoration: BoxDecoration(
        color: const Color(0xF7080E28),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Brand.cyan.withValues(alpha: 0.2)),
        boxShadow: [BoxShadow(color: Brand.cyan.withValues(alpha: 0.12), blurRadius: 32, offset: const Offset(0, -8))],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Brand.green.withValues(alpha: 0.15)),
                  child: Icon(Icons.check, size: 15, color: Brand.green),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Price detected automatically',
                    style: TextStyle(fontSize: 11, color: Brand.green, fontWeight: FontWeight.w500),
                  ),
                ),
                IconButton(
                  tooltip: 'Read price aloud',
                  onPressed: _speakDetected,
                  icon: Icon(Icons.volume_up_outlined, size: 20, color: Brand.cyan),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1), width: 0.6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Caption('DETECTED PRICE', color: _faint),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_s.rates.flagOf(d.currency)} ${d.originalPrice}',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500, color: Colors.white),
                        ),
                      ),
                      // Tap to correct the currency when the tag had no (clear) symbol.
                      PLDropdown<String>(
                        value: d.currency,
                        radius: 8,
                        background: Brand.cyan.withValues(alpha: 0.14),
                        borderColor: Colors.transparent,
                        menuColor: const Color(0xFF0C1430),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF7DA9F0)),
                        options: [for (final c in _s.rates.allCurrencies) (c, c)],
                        onChanged: _changeDetectedCurrency,
                      ),
                    ],
                  ),
                  Text(name, style: const TextStyle(fontSize: 10, color: _faint)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text.rich(
                TextSpan(
                  style: const TextStyle(fontSize: 10),
                  children: [
                    TextSpan(
                      text: '$symbol → ${d.currency}',
                      style: const TextStyle(color: Color(0xFF7DA9F0)),
                    ),
                    const TextSpan(
                      text: '  ·  ',
                      style: TextStyle(color: _faint),
                    ),
                    TextSpan(
                      text: _s.settings.gps
                          ? '📍 confirmed by GPS · ${_s.rates.countryOf(d.currency)}'
                          : 'detected from the tag symbol',
                      style: TextStyle(color: Brand.green),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Brand.cyan.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Brand.cyan.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Caption('CONVERTED TO MYR', color: Brand.cyan),
                  const SizedBox(height: 4),
                  Text(
                    Fmt.rm(_converted),
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: Brand.cyan),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                CircleIconButton(
                  icon: Icons.close,
                  size: 44,
                  background: Colors.white.withValues(alpha: 0.08),
                  color: const Color(0xFFAAAAAA),
                  onTap: () => AppRoutes.back(context),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 10,
                  child: OutlinePillButton(
                    label: 'Continue Scan',
                    icon: Icons.document_scanner_outlined,
                    color: Brand.cyan,
                    background: Colors.white.withValues(alpha: 0.06),
                    borderColor: Brand.cyan.withValues(alpha: 0.3),
                    fontSize: 12,
                    height: 44,
                    onTap: _scanNext,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 14,
                  child: GradientButton(
                    label: 'Add to Cart',
                    icon: Icons.shopping_cart_outlined,
                    height: 44,
                    fontSize: 12,
                    onTap: () {
                      _addDetectedToCart();
                      _scanNext();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Center(
              child: GestureDetector(
                onTap: () => _setCashierMode(true),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt, size: 12, color: Brand.cyan.withValues(alpha: 0.7)),
                    const SizedBox(width: 4),
                    Text(
                      'Enable Cashier Mode to auto-add without tapping',
                      style: TextStyle(fontSize: 10, color: Brand.cyan.withValues(alpha: 0.7)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live camera picture, scaled to cover the whole screen.
class _CameraBackground extends StatelessWidget {
  final CameraController camera;

  const _CameraBackground(this.camera, {super.key});

  @override
  Widget build(BuildContext context) {
    // previewSize is in the sensor's landscape orientation; the screen is portrait.
    final size = camera.value.previewSize ?? const Size(1280, 720);
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(width: size.height, height: size.width, child: CameraPreview(camera)),
      ),
    );
  }
}

/// Cyan corner brackets around the scan frame.
class _CornerPainter extends CustomPainter {
  const _CornerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const len = 28.0, r = 12.0;
    final paint = Paint()
      ..color = Brand.cyan
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    final corners = [
      Path()
        ..moveTo(0, len)
        ..lineTo(0, r)
        ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
        ..lineTo(len, 0),
      Path()
        ..moveTo(w - len, 0)
        ..lineTo(w - r, 0)
        ..arcToPoint(Offset(w, r), radius: const Radius.circular(r))
        ..lineTo(w, len),
      Path()
        ..moveTo(w, h - len)
        ..lineTo(w, h - r)
        ..arcToPoint(Offset(w - r, h), radius: const Radius.circular(r))
        ..lineTo(w - len, h),
      Path()
        ..moveTo(len, h)
        ..lineTo(r, h)
        ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))
        ..lineTo(0, h - len),
    ];
    for (final c in corners) {
      canvas.drawPath(c, paint);
    }
  }

  @override
  bool shouldRepaint(_CornerPainter oldDelegate) => false;
}
