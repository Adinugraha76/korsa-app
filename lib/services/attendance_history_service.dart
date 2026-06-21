import 'package:supabase_flutter/supabase_flutter.dart';

/// Menyediakan data riwayat absensi seluruh karyawan untuk tampilan HRD.
/// Menggabungkan data dari attendance_logs (Hadir/Terlambat)
/// dan leave_requests (Cuti/Izin/Sakit).
class AttendanceHistoryService {
  final _supabase = Supabase.instance.client;

  // ── Daftar riwayat ─────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getHistory({
    required DateTime startDate,
    required DateTime endDate,
    String? department,
    String? filterUserId,
    String? statusFilter, // Hadir | Terlambat | Cuti | Izin | Sakit | null = semua
    String searchName = '',
  }) async {
    final start = _ds(startDate);
    final end = _ds(endDate);
    final result = <Map<String, dynamic>>[];

    // ── Ambil dari attendance_logs ──────────────────────────────────────────
    final bool needAttendance = statusFilter == null ||
        statusFilter == 'Hadir' ||
        statusFilter == 'Terlambat';

    if (needAttendance) {
      var query = _supabase
          .from('attendance_logs')
          .select(
            'id, user_id, attendance_date, check_in_time, check_out_time, '
            'is_late, late_minutes, overtime_minutes, work_points, status',
          )
          .gte('attendance_date', start)
          .lte('attendance_date', end);

      if (statusFilter == 'Hadir') query = query.eq('is_late', false);
      if (statusFilter == 'Terlambat') query = query.eq('is_late', true);
      if (filterUserId != null) query = query.eq('user_id', filterUserId);

      final logsRaw =
          await query.order('attendance_date', ascending: false);
      final logs = List<Map<String, dynamic>>.from(logsRaw);

      if (logs.isNotEmpty) {
        final profileMap = await _fetchProfiles(
          logs.map((l) => l['user_id'] as String).toSet().toList(),
        );

        for (final log in logs) {
          final uid = log['user_id'] as String;
          final profile = profileMap[uid] ?? {};
          final name = (profile['full_name'] ?? '') as String;

          if (department != null && profile['department'] != department) {
            continue;
          }
          if (searchName.isNotEmpty &&
              !name.toLowerCase().contains(searchName.toLowerCase())) {
            continue;
          }

          final isLate = log['is_late'] as bool? ?? false;
          result.add({
            'record_type': 'attendance',
            'user_id': uid,
            'full_name': name,
            'department': profile['department'] ?? '-',
            'position': profile['position'] ?? '-',
            'attendance_date': log['attendance_date'] ?? '',
            'check_in_time': log['check_in_time'],
            'check_out_time': log['check_out_time'],
            'is_late': isLate,
            'late_minutes': log['late_minutes'] ?? 0,
            'overtime_minutes': log['overtime_minutes'] ?? 0,
            'work_points': log['work_points'] ?? 0,
            'status_kehadiran': isLate ? 'Terlambat' : 'Hadir',
          });
        }
      }
    }

    // ── Ambil dari leave_requests (approved) ───────────────────────────────
    final leaveTypes = ['Cuti', 'Izin', 'Sakit'];
    final bool needLeave = statusFilter == null ||
        leaveTypes.contains(statusFilter);

    if (needLeave) {
      var leaveQ = _supabase
          .from('leave_requests')
          .select(
            'id, user_id, leave_type, start_date, end_date, days_count, reason',
          )
          .eq('status', 'approved')
          .lte('start_date', end)
          .gte('end_date', start);

      if (statusFilter != null && leaveTypes.contains(statusFilter)) {
        leaveQ = leaveQ.eq('leave_type', statusFilter);
      }
      if (filterUserId != null) leaveQ = leaveQ.eq('user_id', filterUserId);

      final leavesRaw =
          await leaveQ.order('start_date', ascending: false);
      final leaves = List<Map<String, dynamic>>.from(leavesRaw);

      if (leaves.isNotEmpty) {
        final profileMap = await _fetchProfiles(
          leaves.map((l) => l['user_id'] as String).toSet().toList(),
        );

        for (final leave in leaves) {
          final uid = leave['user_id'] as String;
          final profile = profileMap[uid] ?? {};
          final name = (profile['full_name'] ?? '') as String;

          if (department != null && profile['department'] != department) {
            continue;
          }
          if (searchName.isNotEmpty &&
              !name.toLowerCase().contains(searchName.toLowerCase())) {
            continue;
          }

          result.add({
            'record_type': 'leave',
            'user_id': uid,
            'full_name': name,
            'department': profile['department'] ?? '-',
            'position': profile['position'] ?? '-',
            'attendance_date': leave['start_date'] ?? '',
            'check_in_time': null,
            'check_out_time': null,
            'is_late': false,
            'late_minutes': 0,
            'overtime_minutes': 0,
            'work_points': 0,
            'status_kehadiran': leave['leave_type'] ?? 'Cuti',
            'leave_period':
                '${leave['start_date']} s/d ${leave['end_date']} (${leave['days_count']} hari)',
          });
        }
      }
    }

    // Sort: tanggal terbaru → nama A-Z
    result.sort((a, b) {
      final dc = (b['attendance_date'] as String)
          .compareTo(a['attendance_date'] as String);
      if (dc != 0) return dc;
      return (a['full_name'] as String).compareTo(b['full_name'] as String);
    });

    return result;
  }

  // ── Rekap ──────────────────────────────────────────────────────────────────

  Future<Map<String, int>> getSummary({
    required DateTime startDate,
    required DateTime endDate,
    String? department,
    String? filterUserId,
  }) async {
    final start = _ds(startDate);
    final end = _ds(endDate);

    List<String>? deptUserIds;
    if (department != null || filterUserId != null) {
      var pQuery =
          _supabase.from('profiles').select('id').eq('role', 'employee');
      if (department != null) pQuery = pQuery.eq('department', department);
      if (filterUserId != null) pQuery = pQuery.eq('id', filterUserId);
      final pRaw = await pQuery;
      deptUserIds = List<Map<String, dynamic>>.from(pRaw)
          .map((p) => p['id'] as String)
          .toList();
      if (deptUserIds.isEmpty) {
        return {
          'hadir': 0,
          'terlambat': 0,
          'cuti': 0,
          'lembur': 0,
          'alpha': 0,
        };
      }
    }

    Future<List> runQuery(dynamic q) async => List.from(await q);

    var qHadir = _supabase
        .from('attendance_logs')
        .select('id')
        .gte('attendance_date', start)
        .lte('attendance_date', end)
        .eq('is_late', false);

    var qLate = _supabase
        .from('attendance_logs')
        .select('id')
        .gte('attendance_date', start)
        .lte('attendance_date', end)
        .eq('is_late', true);

    var qLembur = _supabase
        .from('attendance_logs')
        .select('id')
        .gte('attendance_date', start)
        .lte('attendance_date', end)
        .gt('overtime_minutes', 0);

    var qCuti = _supabase
        .from('leave_requests')
        .select('id')
        .eq('status', 'approved')
        .lte('start_date', end)
        .gte('end_date', start);

    if (deptUserIds != null) {
      qHadir = qHadir.inFilter('user_id', deptUserIds);
      qLate = qLate.inFilter('user_id', deptUserIds);
      qLembur = qLembur.inFilter('user_id', deptUserIds);
      qCuti = qCuti.inFilter('user_id', deptUserIds);
    }

    final results = await Future.wait([
      runQuery(qHadir),
      runQuery(qLate),
      runQuery(qLembur),
      runQuery(qCuti),
    ]);

    return {
      'hadir': results[0].length,
      'terlambat': results[1].length,
      'cuti': results[3].length,
      'lembur': results[2].length,
      'alpha': 0,
    };
  }

  // ── Chart data: monthly trend (6 bulan terakhir) ───────────────────────────

  Future<List<Map<String, dynamic>>> getMonthlyTrend() async {
    final now = DateTime.now();
    final months = <Map<String, dynamic>>[];

    for (int i = 5; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i, 1);
      final start = _ds(m);
      final endRaw = DateTime(m.year, m.month + 1, 0);
      final end = _ds(endRaw);

      final results = await Future.wait([
        _supabase
            .from('attendance_logs')
            .select('id')
            .gte('attendance_date', start)
            .lte('attendance_date', end)
            .eq('is_late', false),
        _supabase
            .from('attendance_logs')
            .select('id')
            .gte('attendance_date', start)
            .lte('attendance_date', end)
            .eq('is_late', true),
        _supabase
            .from('leave_requests')
            .select('id')
            .eq('status', 'approved')
            .gte('end_date', start)
            .lte('start_date', end),
      ]);

      months.add({
        'month': m.month,
        'year': m.year,
        'hadir': (results[0] as List).length,
        'terlambat': (results[1] as List).length,
        'cuti': (results[2] as List).length,
      });
    }
    return months;
  }

  // ── Department insights ────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getDepartmentInsights() async {
    final now = DateTime.now();
    final start = _ds(DateTime(now.year, now.month, 1));
    final end = _ds(now);

    final profilesRaw = await _supabase
        .from('profiles')
        .select('id, department')
        .eq('role', 'employee')
        .not('department', 'is', null);
    final profiles = List<Map<String, dynamic>>.from(profilesRaw);

    final deptUsers = <String, List<String>>{};
    for (final p in profiles) {
      final dept = (p['department'] as String?) ?? '';
      if (dept.isEmpty) continue;
      deptUsers.putIfAbsent(dept, () => []).add(p['id'] as String);
    }

    if (deptUsers.isEmpty) {
      return {'bestDept': '-', 'worstDept': '-'};
    }

    final logsRaw = await _supabase
        .from('attendance_logs')
        .select('user_id, is_late')
        .gte('attendance_date', start)
        .lte('attendance_date', end);
    final logs = List<Map<String, dynamic>>.from(logsRaw);

    final deptHadir = <String, int>{};
    final deptTerlambat = <String, int>{};

    final userDeptMap = <String, String>{};
    for (final entry in deptUsers.entries) {
      for (final uid in entry.value) {
        userDeptMap[uid] = entry.key;
      }
    }

    for (final log in logs) {
      final uid = log['user_id'] as String;
      final dept = userDeptMap[uid];
      if (dept == null) continue;
      if (log['is_late'] == true) {
        deptTerlambat[dept] = (deptTerlambat[dept] ?? 0) + 1;
      } else {
        deptHadir[dept] = (deptHadir[dept] ?? 0) + 1;
      }
    }

    String bestDept = '-';
    String worstDept = '-';
    int maxHadir = -1;
    int maxTerlambat = -1;

    for (final dept in deptUsers.keys) {
      final hadir = deptHadir[dept] ?? 0;
      final terlambat = deptTerlambat[dept] ?? 0;
      if (hadir > maxHadir) {
        maxHadir = hadir;
        bestDept = dept;
      }
      if (terlambat > maxTerlambat) {
        maxTerlambat = terlambat;
        worstDept = dept;
      }
    }

    return {
      'bestDept': bestDept,
      'bestDeptHadir': maxHadir,
      'worstDept': worstDept,
      'worstDeptTerlambat': maxTerlambat,
    };
  }

  // ── Filter helpers ──────────────────────────────────────────────────────────

  Future<List<String>> getDepartments() async {
    final data = await _supabase
        .from('profiles')
        .select('department')
        .not('department', 'is', null);
    return List<Map<String, dynamic>>.from(data)
        .map((p) => (p['department'] as String?) ?? '')
        .where((d) => d.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  Future<List<Map<String, dynamic>>> getAllEmployees() async {
    final data = await _supabase
        .from('profiles')
        .select('id, full_name, department')
        .eq('role', 'employee')
        .order('full_name');
    return List<Map<String, dynamic>>.from(data);
  }

  // ── Private helpers ─────────────────────────────────────────────────────────

  Future<Map<String, Map<String, dynamic>>> _fetchProfiles(
    List<String> userIds,
  ) async {
    if (userIds.isEmpty) return {};
    final raw = await _supabase
        .from('profiles')
        .select('id, full_name, department, position')
        .inFilter('id', userIds);
    return {
      for (final p in List<Map<String, dynamic>>.from(raw))
        p['id'] as String: p,
    };
  }

  String _ds(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';
}
