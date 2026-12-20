import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Zwischenablage für Geheimnisse.
///
/// Android: als „sensibel“ markiert (keine Vorschau im System-Hinweis,
/// Android 13+) und nach [clearAfter] wieder geleert.
final class ClipboardGuard {
  ClipboardGuard({this.clearAfter = const Duration(seconds: 30)});

  static const _channel = MethodChannel('minta/clipboard');

  final Duration clearAfter;
  Timer? _timer;

  Future<void> copySecret(String text) async {
    if (Platform.isAndroid) {
      await _channel.invokeMethod<void>('copy', {'text': text, 'sensitive': true});
    } else {
      await Clipboard.setData(ClipboardData(text: text));
    }
    _timer?.cancel();
    _timer = Timer(clearAfter, clear);
  }

  Future<void> clear() async {
    _timer?.cancel();
    _timer = null;
    if (Platform.isAndroid) {
      await _channel.invokeMethod<void>('clear');
    } else {
      await Clipboard.setData(const ClipboardData(text: ''));
    }
  }
}
