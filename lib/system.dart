import 'package:flutter/services.dart';

/// Opens Android screens Flutter has no API for (see MainActivity.kt).
/// Each returns whether a screen opened; elsewhere they do nothing.
abstract final class System {
  static const _channel = MethodChannel('nomeo/system');

  /// The voice engine's download screen, or the text-to-speech settings.
  static Future<bool> installVoice() => _call('installVoice');

  /// This app's page in Android's settings, to turn the camera back on.
  static Future<bool> openAppSettings() => _call('appSettings');

  /// Whether the camera permission is granted now.
  static Future<bool> cameraAllowed() => _call('cameraAllowed');

  static Future<bool> _call(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
