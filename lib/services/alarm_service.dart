import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';

/// Sets an alarm through the Android system clock app (ACTION_SET_ALARM).
/// Phase 1 deliberately uses the system intent — no background alarm service.
/// The clock app opens prefilled; the user taps save there.
class AlarmService {
  static Future<void> setAlarm({
    required TimeOfDay time,
    required String label,
  }) async {
    final intent = AndroidIntent(
      action: 'android.intent.action.SET_ALARM',
      arguments: <String, dynamic>{
        'android.intent.extra.alarm.HOUR': time.hour,
        'android.intent.extra.alarm.MINUTES': time.minute,
        'android.intent.extra.alarm.MESSAGE':
            label.isEmpty ? 'Sheela Alarm' : label,
        'android.intent.extra.alarm.SKIP_UI': false,
      },
    );
    await intent.launch();
  }
}
