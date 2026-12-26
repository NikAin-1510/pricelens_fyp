import 'dart:io';
import 'dart:ui' show Offset, Rect, Size;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../models/detected_price.dart';
import 'price_parser.dart';

/// What the scanner read in one camera frame.
class ScanFrame {
  /// The price found in the frame, or null if there was none.
  final DetectedPrice? price;

  const ScanFrame(this.price);
}

/// Reads prices from price tags with the phone camera.
///
/// [start] opens the back camera and its live feed. While [reading] is on,
/// frames are run through on-device text recognition (ML Kit) one after
/// another, as fast as the phone can read them, and each result is published
/// on [frame]. [stop] releases the camera; [dispose] also frees the recognizer.
class ScanService {
  static const Map<DeviceOrientation, int> _degrees = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  /// The latest frame that was read; null while not reading.
  final ValueNotifier<ScanFrame?> frame = ValueNotifier(null);

  /// Currency assumed when a tag shows a number without a currency symbol.
  String fallbackCurrency = 'IDR';

  /// The part of the upright camera picture inside the on-screen scan box, as
  /// fractions (0–1) of its width and height. Text outside it is ignored, so a
  /// screen or sign in the background is not taken for the price. Null reads
  /// the whole picture.
  Rect? readArea;

  CameraController? _camera;
  TextRecognizer? _recognizer;
  Future<void>? _starting;
  Future<void>? _stopping;
  bool _reading = false;
  bool _busy = false;
  String _lastLog = '';

  /// The live camera, for showing the preview. Null until [start] finishes.
  CameraController? get camera => (_camera?.value.isInitialized ?? false) ? _camera : null;

  /// Turns reading of the camera feed on or off (the preview keeps running).
  set reading(bool on) {
    _reading = on;
    if (!on) frame.value = null;
  }

  /// Opens the back camera. Throws if there is no camera or permission was denied.
  Future<void> start() => _starting ??= _open();

  Future<void> _open() async {
    try {
      await _stopping; // never open while the previous camera is still closing
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('noCamera', 'This device has no camera.');
      final back = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first);
      final controller = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        // The raw formats ML Kit accepts directly on each platform.
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      await controller.setFlashMode(FlashMode.off);
      // Kept between scans: loading its models again is what makes a scan start slowly.
      _recognizer ??= TextRecognizer();
      _camera = controller;
      await controller.startImageStream(_onImage);
    } catch (_) {
      _starting = null;
      rethrow;
    }
  }

  void _onImage(CameraImage image) {
    if (!_reading || _busy) return; // one frame at a time; the rest are dropped
    _busy = true;
    _read(image).whenComplete(() => _busy = false);
  }

  Future<void> _read(CameraImage image) async {
    final camera = _camera;
    final recognizer = _recognizer;
    if (camera == null || recognizer == null) return;
    try {
      final rotation = _rotationOf(camera);
      final input = _toInputImage(image, rotation);
      if (input == null) return;
      final text = await recognizer.processImage(input);
      if (!_reading) return;

      // Text positions are given in the upright picture, so swap the sides when it was turned.
      final turned = rotation == InputImageRotation.rotation90deg || rotation == InputImageRotation.rotation270deg;
      final width = (turned ? image.height : image.width).toDouble();
      final height = (turned ? image.width : image.height).toDouble();
      final area = Platform.isAndroid ? readArea : null;
      final lines = [
        for (final block in text.blocks)
          for (final line in block.lines)
            if (area == null ||
                area.contains(Offset(line.boundingBox.center.dx / width, line.boundingBox.center.dy / height)))
              OcrLine(line.text, line.boundingBox.height),
      ];
      final price = PriceParser.parse(lines, fallbackCurrency: fallbackCurrency);
      frame.value = ScanFrame(price);
      _log(lines, price);
    } catch (_) {
      // Camera closed mid-frame or the frame couldn't be read — skip it.
    }
  }

  /// How far the frame must be turned to be upright, from the sensor's
  /// mounting angle and how the phone is being held.
  InputImageRotation _rotationOf(CameraController camera) {
    final sensor = camera.description.sensorOrientation;
    if (!Platform.isAndroid) return InputImageRotationValue.fromRawValue(sensor) ?? InputImageRotation.rotation0deg;
    final device = _degrees[camera.value.deviceOrientation] ?? 0;
    final degrees = camera.description.lensDirection == CameraLensDirection.front
        ? (sensor + device) % 360
        : (sensor - device + 360) % 360;
    return InputImageRotationValue.fromRawValue(degrees) ?? InputImageRotation.rotation90deg;
  }

  InputImage? _toInputImage(CameraImage image, InputImageRotation rotation) {
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    final expected = Platform.isAndroid ? InputImageFormat.nv21 : InputImageFormat.bgra8888;
    if (format != expected || image.planes.length != 1) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: expected,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  /// Debug builds only: prints what was read whenever it changes, to help tune [PriceParser].
  void _log(List<OcrLine> lines, DetectedPrice? price) {
    if (!kDebugMode || lines.isEmpty) return;
    final message =
        '[scan] read: ${lines.map((l) => '"${l.text}" (${l.height.round()}px)').join(', ')}'
        '\n[scan] price: ${price == null ? 'none' : '${price.currency} ${price.originalPrice}'}';
    if (message == _lastLog) return;
    _lastLog = message;
    debugPrint(message);
  }

  /// Releases the camera.
  Future<void> stop() => _stopping = _close();

  Future<void> _close() async {
    reading = false;
    final starting = _starting;
    _starting = null;
    try {
      await starting;
    } catch (_) {}
    final camera = _camera;
    _camera = null;
    await camera?.dispose();
  }

  /// Releases the camera and the text recognizer (app shutdown).
  Future<void> dispose() async {
    await stop();
    await _recognizer?.close();
    _recognizer = null;
  }
}
