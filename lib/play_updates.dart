import 'package:flutter/services.dart';

/// One session per launch. Only ad initialization waits for Play, never the UI.
class PlayUpdates {
  static const channel = MethodChannel('kirtag/play-updates');
  static Future<void>? _session;

  static Future<void> start(bool turkish) => _session ??= check(turkish);

  static Future<void> check(bool turkish) async {
    try {
      final info = await channel
          .invokeMapMethod<String, dynamic>('check')
          .timeout(const Duration(seconds: 5));
      if (info == null) {
        return;
      }
      final resume = info['resume'] == true;
      final urgent = resume || (info['priority'] as int? ?? 0) >= 4;
      final String mode;
      if (info['pending'] == true && !resume) {
        mode = 'pending';
      } else if (urgent && info['immediate'] == true) {
        mode = 'immediate';
      } else if (!resume && info['flexible'] == true) {
        mode = 'flexible';
      } else {
        return;
      }
      await channel.invokeMethod<void>(mode, turkish);
    } on Exception {
      // Missing Play, offline, unsupported and canceled flows are non-fatal.
    }
  }
}
