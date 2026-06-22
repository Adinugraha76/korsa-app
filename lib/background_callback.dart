import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'services/background_attendance_service.dart';
import 'services/notification_service.dart';

@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(AttendanceTaskHandler());
}

class AttendanceTaskHandler extends TaskHandler {
  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await dotenv.load(fileName: '.env');
    await Supabase.initialize(
      url: dotenv.env['SUPABASE_URL'] ?? '',
      anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
    );
    await NotificationService.instance.initBackground();
    _initialized = true;
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    try {
      await _ensureInitialized();
      await BackgroundAttendanceService.instance.executeBackgroundCheck();
    } catch (e, st) {
      debugPrint('AttendanceTaskHandler.onStart error: $e');
      debugPrintStack(stackTrace: st);
    }
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    _ensureInitialized().then((_) {
      return BackgroundAttendanceService.instance.executeBackgroundCheck();
    }).catchError((Object e, StackTrace st) {
      debugPrint('AttendanceTaskHandler.onRepeatEvent error: $e');
      debugPrintStack(stackTrace: st);
    });
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  @override
  void onNotificationButtonPressed(String id) {}

  @override
  void onNotificationPressed() {}

  @override
  void onNotificationDismissed() {}

  @override
  void onReceiveData(Object data) {}
}
