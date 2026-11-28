import 'dart:io' show Platform, Process;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Dịch vụ phát âm thanh chuông báo Ting Ting Ting đa nền tảng
class AudioAlarmService {
  /// Phát âm thanh chuông báo hoàn thành
  static void playTingTing() {
    // 1. Kích hoạt phản hồi xúc giác rung máy
    try {
      HapticFeedback.heavyImpact();
      Future.delayed(const Duration(milliseconds: 200), () => HapticFeedback.heavyImpact());
      Future.delayed(const Duration(milliseconds: 400), () => HapticFeedback.heavyImpact());
    } catch (_) {}

    // 2. Kích hoạt âm thanh alert của Flutter
    try {
      SystemSound.play(SystemSoundType.alert);
      Future.delayed(const Duration(milliseconds: 300), () => SystemSound.play(SystemSoundType.alert));
      Future.delayed(const Duration(milliseconds: 600), () => SystemSound.play(SystemSoundType.alert));
    } catch (_) {}

    // 3. Nếu đang chạy trên Windows: Phát trực tiếp âm thanh 3 nốt Ting! Ting! Ting! qua loa PC
    if (!kIsWeb) {
      try {
        if (Platform.isWindows) {
          Process.run('powershell', [
            '-Command',
            '[System.Console]::Beep(1046, 180); Start-Sleep -Milliseconds 80; [System.Console]::Beep(1318, 180); Start-Sleep -Milliseconds 80; [System.Console]::Beep(1568, 350);'
          ]);
        }
      } catch (_) {}
    }
  }
}
