import 'package:flutter/services.dart';

/// Double beep for a late order. Android plays it as an alarm tone.
/// Other platforms fall back to the system alert.
class LateBeep {
  static const _channel = MethodChannel('lokal360/beep');

  static Future<void> play() async {
    try {
      await _channel.invokeMethod<void>('beep');
    } catch (_) {
      await SystemSound.play(SystemSoundType.alert);
    }
  }
}
