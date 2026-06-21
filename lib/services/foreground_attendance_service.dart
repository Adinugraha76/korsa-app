import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:permission_handler/permission_handler.dart';

import '../background_callback.dart';

class ForegroundAttendanceService {
  ForegroundAttendanceService._();

  static final ForegroundAttendanceService instance =
      ForegroundAttendanceService._();

  Future<void> init() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'korsa_foreground_service',
        channelName: 'KORSA Foreground Service',
        channelDescription: 'Memantau absensi radius kantor KORSA',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(30000),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  Future<void> requestPermissions() async {
    final notificationPermission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notificationPermission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    await Permission.location.request();
    await Permission.locationAlways.request();
  }

  Future<ServiceRequestResult> start() async {
    await requestPermissions();

    if (await FlutterForegroundTask.isRunningService) {
      return FlutterForegroundTask.restartService();
    }

    return FlutterForegroundTask.startService(
      serviceId: 256,
      notificationTitle: 'KORSA aktif',
      notificationText: 'Memantau radius kantor',
      notificationIcon: null,
      callback: startCallback,
    );
  }

  Future<ServiceRequestResult> stop() {
    return FlutterForegroundTask.stopService();
  }
}
