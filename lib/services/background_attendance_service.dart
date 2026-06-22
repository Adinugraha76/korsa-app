import 'package:flutter/foundation.dart';

import 'attendance_service.dart';
import 'notification_service.dart';

class BackgroundAttendanceService {
  BackgroundAttendanceService._();

  static final BackgroundAttendanceService instance =
      BackgroundAttendanceService._();

  final AttendanceService _attendanceService = AttendanceService();
  bool _isRunning = false;

  Future<void> executeBackgroundCheck() async {
    if (_isRunning) {
      debugPrint('Background cycle skipped because previous cycle still running.');
      return;
    }
    _isRunning = true;
    debugPrint('Background cycle started');
    try {
      final office = await _attendanceService.getOfficeLocation();
      if (office == null) {
        debugPrint('Office location belum ada');
        return;
      }

      final position = await _attendanceService.getStablePosition();
      if (position == null) {
        debugPrint('GPS belum stabil');
        return;
      }

      final officeLat = (office['latitude'] as num).toDouble();
      final officeLng = (office['longitude'] as num).toDouble();
      final radius = (office['radius_meter'] as num).toDouble();

      final distance = _attendanceService.distanceToOffice(
        currentLat: position.latitude,
        currentLng: position.longitude,
        officeLat: officeLat,
        officeLng: officeLng,
      );

      final safeInsideRadius = radius > 10 ? radius - 10 : radius;
      final safeOutsideRadius = radius + 10;

      if (distance > safeInsideRadius && distance < safeOutsideRadius) {
        debugPrint('Dekat batas radius, menunggu GPS lebih stabil');
        return;
      }

      final isInsideOffice = distance <= safeInsideRadius;
      final now = DateTime.now();
      final isAfterWorkHour = now.hour >= AttendanceService.workEndHour;

      final todayAttendance = await _attendanceService.getTodayAttendance();
      final alreadyCheckedIn = todayAttendance?['check_in_time'] != null;
      final alreadyCheckedOut = todayAttendance?['check_out_time'] != null;

      if (isInsideOffice && !alreadyCheckedIn && !alreadyCheckedOut) {
        await _attendanceService.saveCheckIn(
          latitude: position.latitude,
          longitude: position.longitude,
          isAuto: true,
        );

        await NotificationService.instance.showAttendanceNotification(
          title: 'KORSA',
          body: 'Check-in otomatis berhasil',
        );

        debugPrint('Auto check-in berhasil');
      }

      if (!isInsideOffice &&
          alreadyCheckedIn &&
          !alreadyCheckedOut &&
          isAfterWorkHour) {
        await _attendanceService.saveCheckOut(
          latitude: position.latitude,
          longitude: position.longitude,
          isAuto: true,
        );

        await NotificationService.instance.showAttendanceNotification(
          title: 'KORSA',
          body: 'Check-out otomatis berhasil',
        );

        debugPrint('Auto check-out berhasil');
      }

      debugPrint(
        'Background cycle finished. Jarak: ${distance.toStringAsFixed(2)} meter',
      );
    } catch (e, st) {
      debugPrint('Background Error: $e');
      debugPrintStack(stackTrace: st);
    } finally {
      _isRunning = false;
    }
  }
}
