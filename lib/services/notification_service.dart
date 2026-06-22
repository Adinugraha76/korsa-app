import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'notification_center_service.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(settings: initSettings);

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.requestNotificationsPermission();
  }

  /// Inisialisasi minimal untuk background isolate.
  /// Tidak memanggil requestNotificationsPermission karena tidak ada UI context.
  Future<void> initBackground() async {
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: initSettings);
    } catch (_) {}
  }

  // ── Core show + save ────────────────────────────────────────────────────────

  Future<void> _show({
    required int id,
    required String title,
    required String body,
    String channelId = 'korsa_general_channel',
    String channelName = 'KORSA Notifikasi',
    String type = 'general',
    bool saveToDb = true,
    Map<String, dynamic>? data,
  }) async {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'Notifikasi sistem KORSA',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
    );

    if (saveToDb) {
      await NotificationCenterService.instance.saveForCurrentUser(
        title: title,
        body: body,
        type: type,
        data: data,
      );
    }
  }

  // ── Legacy (backward compatible) ────────────────────────────────────────────

  Future<void> showAttendanceNotification({
    required String title,
    required String body,
  }) async {
    await _show(
      id: 100,
      title: title,
      body: body,
      channelId: 'korsa_attendance_channel',
      channelName: 'KORSA Absensi',
      type: 'attendance',
    );
  }

  // ── Karyawan: absensi ───────────────────────────────────────────────────────

  Future<void> showCheckInNotification({bool isLate = false, int lateMinutes = 0}) async {
    final body = isLate
        ? 'Check in berhasil. Anda terlambat $lateMinutes menit hari ini.'
        : 'Check in berhasil. Semangat bekerja!';
    await _show(
      id: 101,
      title: 'Berhasil Check In',
      body: body,
      channelId: 'korsa_attendance_channel',
      channelName: 'KORSA Absensi',
      type: 'check_in',
    );
  }

  Future<void> showCheckOutNotification({int overtimeMinutes = 0}) async {
    final body = overtimeMinutes > 0
        ? 'Check out berhasil. Lembur $overtimeMinutes menit tercatat.'
        : 'Check out berhasil. Sampai jumpa besok!';
    await _show(
      id: 102,
      title: 'Berhasil Check Out',
      body: body,
      channelId: 'korsa_attendance_channel',
      channelName: 'KORSA Absensi',
      type: 'check_out',
    );
  }

  Future<void> showLateNotification(int lateMinutes) async {
    await _show(
      id: 103,
      title: 'Terlambat Check In',
      body: 'Anda terlambat $lateMinutes menit hari ini.',
      channelId: 'korsa_attendance_channel',
      channelName: 'KORSA Absensi',
      type: 'late',
    );
  }

  Future<void> showOvertimeNotification(int overtimeMinutes) async {
    await _show(
      id: 104,
      title: 'Lembur Tercatat',
      body: 'Lembur $overtimeMinutes menit berhasil tercatat hari ini.',
      channelId: 'korsa_attendance_channel',
      channelName: 'KORSA Absensi',
      type: 'overtime',
    );
  }

  // ── Karyawan: cuti ──────────────────────────────────────────────────────────

  Future<void> showLeaveApprovedNotification({
    required String userId,
    required String leaveType,
    String? period,
  }) async {
    final body = period != null
        ? 'Pengajuan $leaveType Anda untuk periode $period telah disetujui.'
        : 'Pengajuan $leaveType Anda telah disetujui oleh HRD.';

    // Tidak show local (ini untuk karyawan yang device-nya beda dgn HRD)
    // Simpan ke DB supaya tampil di notification center karyawan
    await NotificationCenterService.instance.saveNotification(
      userId: userId,
      title: 'Cuti Disetujui',
      body: body,
      type: 'leave_approved',
    );
  }

  Future<void> showLeaveRejectedNotification({
    required String userId,
    required String leaveType,
    String? period,
  }) async {
    final body = period != null
        ? 'Pengajuan $leaveType Anda untuk periode $period telah ditolak.'
        : 'Pengajuan $leaveType Anda telah ditolak oleh HRD.';

    await NotificationCenterService.instance.saveNotification(
      userId: userId,
      title: 'Cuti Ditolak',
      body: body,
      type: 'leave_rejected',
    );
  }

  // ── HRD: notifikasi ke pusat (simpan ke DB saja) ────────────────────────────

  Future<void> notifyAdminsNewLeaveRequest({
    required String employeeName,
    required String leaveType,
    required String period,
  }) async {
    await NotificationCenterService.instance.saveForAdmins(
      title: 'Pengajuan Cuti Baru',
      body: '$employeeName mengajukan $leaveType ($period). Harap ditinjau.',
      type: 'new_leave_request',
    );
  }

  Future<void> notifyAdminsEmployeeLate({
    required String employeeName,
    required int lateMinutes,
  }) async {
    await NotificationCenterService.instance.saveForAdmins(
      title: 'Karyawan Terlambat',
      body: '$employeeName terlambat $lateMinutes menit hari ini.',
      type: 'employee_late',
    );
  }

  Future<void> notifyAdminsEmployeeOvertime({
    required String employeeName,
    required int overtimeMinutes,
  }) async {
    await NotificationCenterService.instance.saveForAdmins(
      title: 'Karyawan Lembur',
      body: '$employeeName lembur $overtimeMinutes menit hari ini.',
      type: 'employee_overtime',
    );
  }

  Future<void> notifyAdminsContractExpiring({
    required String employeeName,
    required String contractEndDate,
  }) async {
    await NotificationCenterService.instance.saveForAdmins(
      title: 'Kontrak Akan Berakhir',
      body: 'Kontrak $employeeName berakhir pada $contractEndDate.',
      type: 'contract_expiring',
    );
  }
}
