import 'dart:async';

import 'package:flutter/material.dart';

import '../../../services/attendance_service.dart';
import '../../../services/notification_service.dart';
import '../../../utils/error_handler.dart';
import '../../../widgets/attendance_map_widget.dart';

class AttendanceTab extends StatefulWidget {
  const AttendanceTab({super.key});

  @override
  State<AttendanceTab> createState() => _AttendanceTabState();
}

class _AttendanceTabState extends State<AttendanceTab> {
  final AttendanceService attendanceService = AttendanceService();
  Timer? _locationTimer;

  // ── Location state ───────────────────────────────────────────────────────────
  String locationStatus = 'Belum mengecek lokasi';
  double? currentDistance;
  double? _officeRadius;
  double? _officeLat;
  double? _officeLng;
  String? _officeName;
  bool _isInsideOffice = false;
  bool _locationLoaded = false; // true setelah GPS pertama kali diukur

  // ── Attendance state ─────────────────────────────────────────────────────────
  bool isCheckedIn = false;
  bool isCheckedOut = false;
  bool hasHadBreak = false;
  bool isOnBreak = false;
  bool isBreakEnded = false;
  bool isLate = false;
  int lateMinutes = 0;
  int overtimeMinutes = 0;
  int workPoints = 0;

  // ── Display times ────────────────────────────────────────────────────────────
  String checkInTime = '-';
  String checkOutTime = '-';
  String breakTime = '-';
  String breakEndTime = '-';

  // ── History ──────────────────────────────────────────────────────────────────
  final List<Map<String, String>> attendanceHistory = [];
  bool isLoadingHistory = false;
  bool _isRunningCheck = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await loadTodayAttendance();
      await checkOfficeRadius();
      _locationTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => checkOfficeRadius(),
      );
    });
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    super.dispose();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  String _nowTime() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  String _formatTime(dynamic isoString) {
    if (isoString == null) return '-';
    final dt = DateTime.parse(isoString.toString());
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  void _showMessage(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  // ── Load today ───────────────────────────────────────────────────────────────

  Future<void> loadTodayAttendance() async {
    try {
      setState(() => isLoadingHistory = true);

      final data = await attendanceService.getTodayAttendance();

      if (!mounted) return;

      if (data == null) {
        setState(() {
          isCheckedIn = false;
          isCheckedOut = false;
          hasHadBreak = false;
          isOnBreak = false;
          isBreakEnded = false;
          isLate = false;
          lateMinutes = 0;
          overtimeMinutes = 0;
          workPoints = 0;
          checkInTime = '-';
          checkOutTime = '-';
          breakTime = '-';
          breakEndTime = '-';
          attendanceHistory.clear();
          isLoadingHistory = false;
        });
        return;
      }

      final bool hasCheckIn = data['check_in_time'] != null;
      final bool hasBreak = data['break_time'] != null;
      final bool hasBreakEnd = data['break_end_time'] != null;
      final bool hasCheckOut = data['check_out_time'] != null;
      final bool late = data['is_late'] == true;
      final int lateMins = (data['late_minutes'] ?? 0) as int;

      final history = <Map<String, String>>[];
      if (hasCheckIn) {
        final suffix = (late && lateMins > 0) ? ' — Terlambat $lateMins menit' : '';
        history.add({'time': _formatTime(data['check_in_time']), 'status': 'Check-in berhasil$suffix'});
      }
      if (hasBreak) {
        history.add({'time': _formatTime(data['break_time']), 'status': 'Istirahat'});
      }
      if (hasBreakEnd) {
        history.add({'time': _formatTime(data['break_end_time']), 'status': 'Selesai Istirahat'});
      }
      if (hasCheckOut) {
        final ot = (data['overtime_minutes'] ?? 0) as int;
        final suffix = ot > 0 ? ' — Lembur ${ot}m' : '';
        history.add({'time': _formatTime(data['check_out_time']), 'status': 'Check-out berhasil$suffix'});
      }

      setState(() {
        isCheckedIn = hasCheckIn;
        isCheckedOut = hasCheckOut;
        hasHadBreak = hasBreak;
        isOnBreak = hasBreak && !hasBreakEnd && !hasCheckOut;
        isBreakEnded = hasBreakEnd && !hasCheckOut;
        isLate = late;
        lateMinutes = lateMins;
        overtimeMinutes = (data['overtime_minutes'] ?? 0) as int;
        workPoints = (data['work_points'] ?? 0) as int;
        checkInTime = _formatTime(data['check_in_time']);
        checkOutTime = _formatTime(data['check_out_time']);
        breakTime = _formatTime(data['break_time']);
        breakEndTime = _formatTime(data['break_end_time']);
        attendanceHistory
          ..clear()
          ..addAll(history);
        isLoadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoadingHistory = false);
      _showMessage(ErrorHandler.getMessage(e), Colors.red);
    }
  }

  // ── Office radius check ──────────────────────────────────────────────────────

  Future<void> checkOfficeRadius() async {
    if (_isRunningCheck) {
      debugPrint('Timer skipped — previous location check still in progress.');
      return;
    }
    _isRunningCheck = true;
    try {
      final office = await attendanceService.getOfficeLocation();
      if (office == null) throw Exception('Data lokasi kantor belum ada');

      // ── Ekstrak dan simpan office coords SEBELUM menunggu GPS ─────────────────
      // Kritis: jika GPS null/belum stabil, fungsi return early di bawah.
      // Tanpa blok ini, _officeLat/_officeLng tidak pernah diperbarui sehingga
      // map terus menampilkan koordinat lama meskipun DB sudah diubah admin.
      final officeLat = (office['latitude'] as num).toDouble();
      final officeLng = (office['longitude'] as num).toDouble();
      final radius = (office['radius_meter'] as num).toDouble();
      final officeName = office['name'] as String? ?? 'Kantor KORSA';

      debugPrint('=== KORSA Office Location (dari DB) ===');
      debugPrint('  DB LAT    : $officeLat');
      debugPrint('  DB LNG    : $officeLng');
      debugPrint('  DB RADIUS : $radius meter');
      debugPrint('  DB NAME   : $officeName');

      if (!mounted) return;
      setState(() {
        _officeRadius = radius;
        _officeLat = officeLat;
        _officeLng = officeLng;
        _officeName = officeName;
      });
      // ──────────────────────────────────────────────────────────────────────────

      debugPrint('GPS request started');
      final position = await attendanceService.getStablePosition();
      debugPrint('GPS request finished');
      if (position == null) {
        if (!mounted) return;
        setState(() => locationStatus = 'GPS belum stabil, coba tunggu sebentar');
        return;
      }

      final distance = attendanceService.distanceToOffice(
        currentLat: position.latitude,
        currentLng: position.longitude,
        officeLat: officeLat,
        officeLng: officeLng,
      );

      debugPrint('=== KORSA Geofence Debug ===');
      debugPrint('  OFFICE LAT    : $officeLat');
      debugPrint('  OFFICE LNG    : $officeLng');
      debugPrint('  OFFICE RADIUS : $radius meter');
      debugPrint('  User Location : ${position.latitude}, ${position.longitude}');
      debugPrint('  Distance      : ${distance.toStringAsFixed(2)} meter');

      final safeInside = radius > 20 ? radius - 20 : radius;
      final safeOutside = radius + 20;

      if (distance > safeInside && distance < safeOutside) {
        if (!mounted) return;
        setState(() {
          currentDistance = distance;
          _locationLoaded = true;
          locationStatus = 'Dekat batas radius, menunggu GPS lebih stabil';
        });
        debugPrint('  Inside Radius : borderline (${distance.toStringAsFixed(0)}m vs ${radius}m)');
        return;
      }

      final inside = distance <= safeInside;
      final now = DateTime.now();
      final isAfterWorkHour = now.hour >= AttendanceService.workEndHour;

      debugPrint('  Inside Radius : $inside');
      debugPrint('============================');

      if (!mounted) return;
      setState(() {
        currentDistance = distance;
        _locationLoaded = true;
        _isInsideOffice = inside;
        locationStatus = inside
            ? 'Anda berada di area kantor'
            : 'Anda berada di luar area kantor';
      });

      if (inside && !isCheckedIn && !isCheckedOut) {
        await checkIn(isAuto: true, latitude: position.latitude, longitude: position.longitude);
      }

      if (!inside && isCheckedIn && !isCheckedOut && !isOnBreak && isAfterWorkHour) {
        await checkOut(isAuto: true, latitude: position.latitude, longitude: position.longitude);
      }
    } catch (e) {
      if (!mounted) return;
      _showMessage(ErrorHandler.getMessage(e), Colors.red);
    } finally {
      _isRunningCheck = false;
    }
  }

  // ── Check-in ─────────────────────────────────────────────────────────────────

  Future<void> checkIn({
    bool isAuto = false,
    double? latitude,
    double? longitude,
  }) async {
    if (isCheckedIn) {
      if (!isAuto) _showMessage('Anda sudah check-in hari ini', Colors.orange);
      return;
    }
    if (isCheckedOut) {
      if (!isAuto) _showMessage('Anda sudah check-out hari ini', Colors.orange);
      return;
    }

    // ── VALIDASI RADIUS (hanya untuk manual check-in) ─────────────────────────
    if (!isAuto) {
      if (!_locationLoaded) {
        _showMessage(
          'Lokasi belum diperiksa. Tap "Cek Lokasi Kantor" terlebih dahulu.',
          Colors.orange,
        );
        return;
      }
      if (!_isInsideOffice) {
        final distText = currentDistance != null
            ? ' (${currentDistance!.toStringAsFixed(0)} m dari kantor, radius: ${_officeRadius?.toStringAsFixed(0) ?? '?'} m)'
            : '';
        _showMessage(
          'Check-in ditolak. Anda berada di luar radius kantor$distText.',
          Colors.red,
        );
        debugPrint('Check-in DITOLAK — di luar radius. '
            'Jarak: ${currentDistance?.toStringAsFixed(2)} m, '
            'Radius: $_officeRadius m');
        return;
      }
    }
    // ─────────────────────────────────────────────────────────────────────────

    try {
      double lat, lng;
      if (latitude != null && longitude != null) {
        lat = latitude;
        lng = longitude;
      } else {
        final pos = await attendanceService.getCurrentPosition();
        lat = pos.latitude;
        lng = pos.longitude;
      }

      final timeText = _nowTime();
      await attendanceService.saveCheckIn(
        latitude: lat,
        longitude: lng,
        isAuto: isAuto,
      );
      await loadTodayAttendance();

      await NotificationService.instance.showAttendanceNotification(
        title: 'KORSA',
        body: isAuto
            ? 'Check-in otomatis berhasil pada $timeText'
            : 'Check-in berhasil pada $timeText',
      );

      if (!mounted) return;
      final lateMsg = (isLate && lateMinutes > 0) ? ' (Terlambat $lateMinutes menit)' : '';
      _showMessage(
        isAuto ? 'Check-in otomatis berhasil' : 'Check-in berhasil$lateMsg',
        isLate ? Colors.orange : Colors.green,
      );
    } catch (e) {
      if (!mounted) return;
      _showMessage(ErrorHandler.getMessage(e), Colors.red);
    }
  }

  // ── Break start ──────────────────────────────────────────────────────────────

  Future<void> startBreak() async {
    if (!isCheckedIn || isCheckedOut) {
      _showMessage('Anda belum check-in', Colors.red);
      return;
    }

    final timeText = _nowTime();
    try {
      await attendanceService.saveBreak(isAuto: false);
      await loadTodayAttendance();
      if (!mounted) return;
      _showMessage('Istirahat dimulai pada $timeText', Colors.blue);
    } catch (e) {
      if (!mounted) return;
      if (e.toString().contains('ALREADY_HAD_BREAK')) {
        _showMessage('Anda sudah melakukan istirahat hari ini', Colors.orange);
      } else {
        _showMessage('Gagal memulai istirahat: $e', Colors.red);
      }
    }
  }

  // ── Break end ────────────────────────────────────────────────────────────────

  Future<void> endBreak() async {
    if (!isOnBreak) {
      _showMessage('Anda tidak sedang istirahat', Colors.orange);
      return;
    }

    if (!_isInsideOffice) {
      _showMessage(
        'Anda harus berada di area kantor untuk menyelesaikan istirahat',
        Colors.red,
      );
      return;
    }

    final timeText = _nowTime();
    try {
      await attendanceService.saveBreakEnd();
      await loadTodayAttendance();
      if (!mounted) return;
      _showMessage('Istirahat selesai pada $timeText', Colors.green);
    } catch (e) {
      if (!mounted) return;
      _showMessage(ErrorHandler.getMessage(e), Colors.red);
    }
  }

  // ── Check-out ────────────────────────────────────────────────────────────────

  Future<void> checkOut({
    bool isAuto = false,
    double? latitude,
    double? longitude,
  }) async {
    if (!isCheckedIn) {
      if (!isAuto) _showMessage('Anda belum check-in', Colors.red);
      return;
    }
    if (isCheckedOut) {
      if (!isAuto) _showMessage('Anda sudah check-out hari ini', Colors.orange);
      return;
    }
    if (isOnBreak && !isAuto) {
      _showMessage('Selesaikan istirahat terlebih dahulu', Colors.orange);
      return;
    }

    try {
      double lat, lng;
      if (latitude != null && longitude != null) {
        lat = latitude;
        lng = longitude;
      } else {
        final pos = await attendanceService.getCurrentPosition();
        lat = pos.latitude;
        lng = pos.longitude;
      }

      final timeText = _nowTime();
      await attendanceService.saveCheckOut(
        latitude: lat,
        longitude: lng,
        isAuto: isAuto,
      );
      await loadTodayAttendance();

      await NotificationService.instance.showAttendanceNotification(
        title: 'KORSA',
        body: isAuto
            ? 'Check-out otomatis berhasil pada $timeText'
            : 'Check-out berhasil pada $timeText',
      );

      if (!mounted) return;
      final otMsg = overtimeMinutes > 0 ? ' (Lembur ${overtimeMinutes}m)' : '';
      _showMessage(
        isAuto ? 'Check-out otomatis berhasil' : 'Check-out berhasil$otMsg',
        Colors.green,
      );
    } catch (e) {
      if (!mounted) return;
      if (isAuto) return;
      final msg = e.toString();
      if (msg.contains('BEFORE_WORK_END')) {
        _showMessage('Belum waktunya pulang kerja', Colors.orange);
      } else if (msg.contains('ON_BREAK')) {
        _showMessage('Selesaikan istirahat terlebih dahulu', Colors.orange);
      } else {
        _showMessage('Gagal check-out: $e', Colors.red);
      }
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final statusText = !isCheckedIn
        ? 'Belum Absen'
        : isCheckedOut
        ? 'Sudah Pulang'
        : isOnBreak
        ? 'Sedang Istirahat'
        : isBreakEnded
        ? 'Sedang Bekerja'
        : 'Sudah Hadir';

    final statusColor = !isCheckedIn
        ? Colors.grey
        : isCheckedOut
        ? Colors.indigo
        : isOnBreak
        ? Colors.orange
        : isBreakEnded
        ? Colors.teal
        : Colors.green;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Absensi',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header banner ──────────────────────────────────────────────
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                    ),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                          Icons.fingerprint_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Absensi Karyawan',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Pantau status kehadiran, check-in, check-out, dan istirahat.',
                              style: TextStyle(color: Colors.white70, height: 1.4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),
                const Text(
                  'Status Hari Ini',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),

                // ── Info cards row 1: Status | Check-in ───────────────────────
                Row(
                  children: [
                    Expanded(
                      child: _infoCard(
                        title: 'Status',
                        value: statusText,
                        icon: Icons.verified_rounded,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _infoCard(
                        title: 'Check-in',
                        value: checkInTime,
                        icon: Icons.login_rounded,
                        color: Colors.green,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Info cards row 2: Istirahat | Selesai Istirahat ───────────
                Row(
                  children: [
                    Expanded(
                      child: _infoCard(
                        title: 'Istirahat',
                        value: breakTime,
                        icon: Icons.free_breakfast_rounded,
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _infoCard(
                        title: 'Selesai Istirahat',
                        value: breakEndTime,
                        icon: Icons.play_circle_rounded,
                        color: Colors.teal,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Info cards row 3: Check-out | Work Points ─────────────────
                Row(
                  children: [
                    Expanded(
                      child: _infoCard(
                        title: 'Check-out',
                        value: checkOutTime,
                        icon: Icons.logout_rounded,
                        color: Colors.indigo,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _infoCard(
                        title: 'Work Points',
                        value: isCheckedOut ? workPoints.toString() : '-',
                        icon: Icons.workspace_premium_rounded,
                        color: Colors.amber,
                      ),
                    ),
                  ],
                ),

                // ── Late badge ────────────────────────────────────────────────
                if (isCheckedIn && isLate && lateMinutes > 0) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.access_alarm_rounded, color: Colors.orange.shade700, size: 20),
                        const SizedBox(width: 10),
                        Text(
                          'Terlambat $lateMinutes menit dari jam ${AttendanceService.workStartHour.toString().padLeft(2, '0')}:${AttendanceService.workStartMinute.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            color: Colors.orange.shade800,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // ── Overtime badge ────────────────────────────────────────────
                if (isCheckedOut && overtimeMinutes > 0) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.purple.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.purple.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.more_time_rounded, color: Colors.purple.shade700, size: 20),
                        const SizedBox(width: 10),
                        Text(
                          'Lembur $overtimeMinutes menit',
                          style: TextStyle(
                            color: Colors.purple.shade800,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 22),

                // ── Status Lokasi + Peta ──────────────────────────────────────
                const Text(
                  'Status Lokasi',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),

                // Widget peta modular — dapat dihapus kapan saja tanpa
                // mempengaruhi logika check-in/check-out atau geofence.
                AttendanceMapWidget(
                  officeLat: _officeLat,
                  officeLng: _officeLng,
                  officeName: _officeName,
                  officeRadius: _officeRadius,
                  distanceToOffice: currentDistance,
                  isInsideOffice: _locationLoaded ? _isInsideOffice : null,
                ),

                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: checkOfficeRadius,
                    icon: const Icon(Icons.gps_fixed_rounded),
                    label: const Text('Cek Lokasi Kantor'),
                  ),
                ),

                const SizedBox(height: 22),
                const Text(
                  'Aksi Absensi',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),

                // ── Check In ──────────────────────────────────────────────────
                // Tombol disabled jika: sudah check-in/out ATAU GPS sudah dimuat
                // dan terdeteksi di luar radius kantor.
                Builder(
                  builder: (context) {
                    final alreadyDone = isCheckedIn || isCheckedOut;
                    final outsideAfterLoad = _locationLoaded && !_isInsideOffice;
                    final disabled = alreadyDone || outsideAfterLoad;

                    return Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: disabled ? null : () => checkIn(),
                            icon: Icon(
                              outsideAfterLoad && !alreadyDone
                                  ? Icons.location_off_rounded
                                  : Icons.fingerprint_rounded,
                            ),
                            label: Text(
                              outsideAfterLoad && !alreadyDone
                                  ? 'Di Luar Area Kantor'
                                  : 'Check-in',
                            ),
                          ),
                        ),
                        if (outsideAfterLoad && !alreadyDone) ...[
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.info_outline_rounded,
                                  size: 13, color: Colors.red.shade400),
                              const SizedBox(width: 4),
                              Text(
                                'Check-in hanya bisa dilakukan di dalam radius kantor',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.red.shade400,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),

                // ── Istirahat ─────────────────────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: (!isCheckedIn || isCheckedOut) ? null : startBreak,
                    icon: const Icon(Icons.free_breakfast_rounded),
                    label: const Text('Istirahat'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orange,
                      side: const BorderSide(color: Colors.orange),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // ── Selesai Istirahat ─────────────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: isOnBreak ? endBreak : null,
                    icon: const Icon(Icons.play_circle_rounded),
                    label: const Text('Selesai Istirahat'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.teal,
                      side: BorderSide(
                        color: isOnBreak ? Colors.teal : Colors.grey.shade300,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // ── Check Out ─────────────────────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: (!isCheckedIn || isCheckedOut) ? null : () => checkOut(),
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Check-out'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.indigo,
                      side: BorderSide(
                        color: (isCheckedIn && !isCheckedOut)
                            ? Colors.indigo
                            : Colors.grey.shade300,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 22),
                const Text(
                  'Riwayat Absensi Hari Ini',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),

                // ── History ───────────────────────────────────────────────────
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: isLoadingHistory
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : attendanceHistory.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Belum ada riwayat absensi hari ini',
                            textAlign: TextAlign.center,
                          ),
                        )
                      : Column(
                          children: attendanceHistory.map((item) {
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Colors.blue.withValues(alpha: 0.12),
                                child: const Icon(
                                  Icons.access_time_rounded,
                                  color: Colors.blue,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                item['status'] ?? '',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(item['time'] ?? ''),
                            );
                          }).toList(),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Info card widget ─────────────────────────────────────────────────────────

  Widget _infoCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }
}
