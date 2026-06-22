import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'notification_service.dart';

class AttendanceService {
  final _supabase = Supabase.instance.client;

  /// Jam masuk kerja resmi
  static const int workStartHour = 8;
  static const int workStartMinute = 0;

  /// Jam pulang kerja resmi
  static const int workEndHour = 17;

  // ── Office location ─────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> getOfficeLocation() async {
    // ORDER BY id ASC → selalu ambil row canonical yang sama dengan admin page.
    final data = await _supabase
        .from('office_locations')
        .select()
        .order('id', ascending: true)
        .limit(1)
        .maybeSingle();

    if (data == null) {
      debugPrint('getOfficeLocation: TIDAK ADA DATA di tabel office_locations');
    } else {
      debugPrint('getOfficeLocation: id=${data['id']} '
          'lat=${data['latitude']} lng=${data['longitude']} '
          'radius=${data['radius_meter']}');
    }
    return data;
  }

  // ── GPS helpers ─────────────────────────────────────────────────────────────

  Future<Position> getCurrentPosition() async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) throw Exception('Layanan lokasi belum aktif');

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw Exception('Izin lokasi ditolak');
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Izin lokasi ditolak permanen');
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );
  }

  Future<Position?> getStablePosition({
    int samples = 3,
    Duration gap = const Duration(seconds: 1),
    double maxAccuracyMeters = 50,
  }) async {
    final readings = <Position>[];

    final cached = await Geolocator.getLastKnownPosition();
    if (cached != null) readings.add(cached);

    for (var i = 0; i < samples; i++) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 0,
          ),
        ).timeout(const Duration(seconds: 10));
        if (pos.accuracy <= maxAccuracyMeters) readings.add(pos);
      } catch (_) {}
      if (i < samples - 1) await Future.delayed(gap);
    }

    if (readings.isEmpty) return null;
    readings.sort((a, b) => a.accuracy.compareTo(b.accuracy));
    return readings.first;
  }

  double distanceToOffice({
    required double currentLat,
    required double currentLng,
    required double officeLat,
    required double officeLng,
  }) {
    return Geolocator.distanceBetween(
      currentLat,
      currentLng,
      officeLat,
      officeLng,
    );
  }

  // ── Today's record ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> getTodayAttendance() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    return await _supabase
        .from('attendance_logs')
        .select()
        .eq('user_id', user.id)
        .eq('attendance_date', _dateString(DateTime.now()))
        .maybeSingle();
  }

  // ── Check-in ─────────────────────────────────────────────────────────────────
  // Saves is_late and late_minutes automatically.

  Future<void> saveCheckIn({
    required double latitude,
    required double longitude,
    required bool isAuto,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    final now = DateTime.now();
    final todayDate = _dateString(now);

    final isLate = now.hour > workStartHour ||
        (now.hour == workStartHour && now.minute > workStartMinute);
    final lateMinutes = isLate
        ? (now.hour - workStartHour) * 60 + (now.minute - workStartMinute)
        : 0;

    final existing = await _supabase
        .from('attendance_logs')
        .select('id, check_in_time')
        .eq('user_id', user.id)
        .eq('attendance_date', todayDate)
        .maybeSingle();

    if (existing != null && existing['check_in_time'] != null) {
      debugPrint('Check-in sudah ada, skip: user=${user.id} date=$todayDate');
      return;
    }

    final payload = <String, dynamic>{
      'user_id': user.id,
      'attendance_date': todayDate,
      'check_in_time': now.toIso8601String(),
      'status': 'checked_in',
      'latitude': latitude,
      'longitude': longitude,
      'source': isAuto ? 'auto' : 'manual',
      'is_late': isLate,
      'late_minutes': lateMinutes,
      'overtime_minutes': 0,
      'work_points': 0,
      'updated_at': now.toIso8601String(),
    };

    if (existing == null) {
      try {
        await _supabase.from('attendance_logs').insert({
          ...payload,
          'created_at': now.toIso8601String(),
        });
        debugPrint('Check-in insert success: user=${user.id} date=$todayDate source=${isAuto ? "auto" : "manual"}');
      } on PostgrestException catch (e) {
        if (e.code == '23505') {
          // Race condition: isolate lain sudah insert lebih dulu.
          // Unique constraint (user_id, attendance_date) menangkap duplikat.
          debugPrint('Duplicate attendance prevented for user: ${user.id} date=$todayDate');
          return;
        }
        rethrow;
      }
    } else {
      await _supabase
          .from('attendance_logs')
          .update(payload)
          .eq('user_id', user.id)
          .eq('attendance_date', todayDate);
      debugPrint('Check-in update success: user=${user.id} date=$todayDate');
    }

    // Fire-and-forget: notifikasi tidak boleh gagalkan proses utama
    _postCheckInNotifications(user.id, isLate, lateMinutes);
  }

  // ── Break start (once per day) ──────────────────────────────────────────────
  // Throws 'ALREADY_HAD_BREAK' if break_time already set.

  Future<void> saveBreak({required bool isAuto}) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    final now = DateTime.now();
    final todayDate = _dateString(now);

    final existing = await _supabase
        .from('attendance_logs')
        .select('id, check_in_time, break_time')
        .eq('user_id', user.id)
        .eq('attendance_date', todayDate)
        .maybeSingle();

    if (existing == null) throw Exception('Data check-in hari ini belum ada');
    if (existing['break_time'] != null) throw Exception('ALREADY_HAD_BREAK');

    await _supabase
        .from('attendance_logs')
        .update({
          'break_time': now.toIso8601String(),
          'status': 'on_break',
          'source': isAuto ? 'auto' : 'manual',
          'updated_at': now.toIso8601String(),
        })
        .eq('user_id', user.id)
        .eq('attendance_date', todayDate);
  }

  // ── Break end ─────────────────────────────────────────────────────────────────
  // Caller (UI) must verify user is inside office radius before calling.

  Future<void> saveBreakEnd() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    final now = DateTime.now();
    final todayDate = _dateString(now);

    final existing = await _supabase
        .from('attendance_logs')
        .select('id, break_time, break_end_time')
        .eq('user_id', user.id)
        .eq('attendance_date', todayDate)
        .maybeSingle();

    if (existing == null || existing['break_time'] == null) {
      throw Exception('Anda belum memulai istirahat');
    }
    if (existing['break_end_time'] != null) {
      throw Exception('Istirahat sudah selesai');
    }

    await _supabase
        .from('attendance_logs')
        .update({
          'break_end_time': now.toIso8601String(),
          'status': 'working',
          'updated_at': now.toIso8601String(),
        })
        .eq('user_id', user.id)
        .eq('attendance_date', todayDate);
  }

  // ── Check-out ─────────────────────────────────────────────────────────────────
  // Throws 'BEFORE_WORK_END' for manual checkout before workEndHour.
  // Throws 'ON_BREAK' if status is still on_break.
  // Saves overtime_minutes and work_points automatically.

  Future<void> saveCheckOut({
    required double latitude,
    required double longitude,
    required bool isAuto,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    final now = DateTime.now();
    final todayDate = _dateString(now);

    if (!isAuto && now.hour < workEndHour) {
      throw Exception('BEFORE_WORK_END');
    }

    final existing = await _supabase
        .from('attendance_logs')
        .select('id, check_in_time, check_out_time, status')
        .eq('user_id', user.id)
        .eq('attendance_date', todayDate)
        .maybeSingle();

    if (existing == null) throw Exception('Data check-in hari ini belum ada');
    if (existing['check_out_time'] != null) {
      debugPrint('Check-out sudah ada, skip: user=${user.id} date=$todayDate');
      return;
    }

    if (existing['status'] == 'on_break') throw Exception('ON_BREAK');

    final int overtimeMinutes;
    if (now.hour > workEndHour) {
      overtimeMinutes = (now.hour - workEndHour) * 60 + now.minute;
    } else if (now.hour == workEndHour && now.minute > 0) {
      overtimeMinutes = now.minute;
    } else {
      overtimeMinutes = 0;
    }

    final workPoints = now.hour >= workEndHour ? 1 : 0;

    await _supabase
        .from('attendance_logs')
        .update({
          'check_out_time': now.toIso8601String(),
          'status': 'checked_out',
          'latitude': latitude,
          'longitude': longitude,
          'source': isAuto ? 'auto' : 'manual',
          'overtime_minutes': overtimeMinutes,
          'work_points': workPoints,
          'updated_at': now.toIso8601String(),
        })
        .eq('user_id', user.id)
        .eq('attendance_date', todayDate);

    debugPrint('Check-out success: user=${user.id} date=$todayDate overtime=${overtimeMinutes}m points=$workPoints source=${isAuto ? "auto" : "manual"}');

    _postCheckOutNotifications(user.id, overtimeMinutes);
  }

  // ── Notification helpers (fire-and-forget) ───────────────────────────────────

  Future<void> _postCheckInNotifications(
    String userId,
    bool isLate,
    int lateMinutes,
  ) async {
    try {
      await NotificationService.instance.showCheckInNotification(
        isLate: isLate,
        lateMinutes: lateMinutes,
      );
      if (isLate) {
        final name = await _getFullName(userId);
        await NotificationService.instance.notifyAdminsEmployeeLate(
          employeeName: name,
          lateMinutes: lateMinutes,
        );
      }
    } catch (_) {}
  }

  Future<void> _postCheckOutNotifications(
    String userId,
    int overtimeMinutes,
  ) async {
    try {
      await NotificationService.instance.showCheckOutNotification(
        overtimeMinutes: overtimeMinutes,
      );
      if (overtimeMinutes > 0) {
        final name = await _getFullName(userId);
        await NotificationService.instance.notifyAdminsEmployeeOvertime(
          employeeName: name,
          overtimeMinutes: overtimeMinutes,
        );
      }
    } catch (_) {}
  }

  Future<String> _getFullName(String userId) async {
    try {
      final profile = await _supabase
          .from('profiles')
          .select('full_name')
          .eq('id', userId)
          .maybeSingle();
      return (profile?['full_name'] as String?) ?? 'Karyawan';
    } catch (_) {
      return 'Karyawan';
    }
  }

  // ── Private helper ───────────────────────────────────────────────────────────

  String _dateString(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';
}
