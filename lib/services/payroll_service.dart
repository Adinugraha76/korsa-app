import 'package:supabase_flutter/supabase_flutter.dart';

class PayrollService {
  final _supabase = Supabase.instance.client;

  static const int baseSalary = 3200000;
  static const int defaultAttendanceAllowance = 300000;
  static const int defaultTransportAllowance = 150000;
  static const int defaultMealAllowance = 150000;

  /// Potongan keterlambatan per menit (Rp)
  static const int lateDeductionPerMinute = 500;

  /// Tarif lembur per jam (Rp)
  static const int overtimeRatePerHour = 15000;

  /// Nilai insentif per poin kerja (Rp)
  /// DB migration required:
  ///   ALTER TABLE payrolls ADD COLUMN IF NOT EXISTS incentive_pay INTEGER DEFAULT 0;
  static const int workPointValue = 10000;

  Future<List<Map<String, dynamic>>> getAllPayrolls() async {
    final data = await _supabase
        .from('payrolls')
        .select('''
      *,
      employee:profiles!payrolls_user_id_fkey(
        full_name,
        department,
        position,
        role
      ),
      generator:profiles!payrolls_generated_by_fkey(
        full_name
      )
    ''')
        .order('year', ascending: false)
        .order('month', ascending: false)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<List<Map<String, dynamic>>> getMyPayrolls() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    final data = await _supabase
        .from('payrolls')
        .select('''
          *,
          employee:profiles!payrolls_user_id_fkey(
            full_name,
            department,
            position
          )
        ''')
        .eq('user_id', user.id)
        .order('year', ascending: false)
        .order('month', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<Map<String, dynamic>?> getLatestMyPayroll() async {
    final list = await getMyPayrolls();
    if (list.isEmpty) return null;
    return list.first;
  }

  int positionAllowanceFor(String position, String role) {
    final pos = position.toLowerCase();

    if (role == 'admin') return 1000000;
    if (pos.contains('supervisor')) return 600000;
    if (pos.contains('programmer') || pos.contains('it')) return 700000;
    if (pos.contains('manager')) return 1000000;
    return 200000;
  }

  int calculateAttendanceAllowance(int presentDays) {
    if (presentDays >= 22) return defaultAttendanceAllowance;
    final proportional = (defaultAttendanceAllowance / 22) * presentDays;
    return proportional.round();
  }

  Future<int> countPresentDays({
    required String userId,
    required int month,
    required int year,
  }) async {
    final data = await _supabase
        .from('attendance_logs')
        .select('attendance_date')
        .eq('user_id', userId)
        .gte('attendance_date', _monthStart(month, year))
        .lte('attendance_date', _monthEnd(month, year));

    // Deduplicate by date to guard against duplicate rows
    final uniqueDates = <String>{};
    for (final row in List<Map<String, dynamic>>.from(data)) {
      final date = row['attendance_date'];
      if (date != null) uniqueDates.add(date.toString());
    }
    return uniqueDates.length;
  }

  /// Sum of late_minutes for all attendance records in the month.
  Future<int> sumLateMinutes({
    required String userId,
    required int month,
    required int year,
  }) async {
    final data = await _supabase
        .from('attendance_logs')
        .select('late_minutes')
        .eq('user_id', userId)
        .gte('attendance_date', _monthStart(month, year))
        .lte('attendance_date', _monthEnd(month, year));

    int total = 0;
    for (final row in List<Map<String, dynamic>>.from(data)) {
      total += (row['late_minutes'] ?? 0) as int;
    }
    return total;
  }

  /// Sum of overtime_minutes for all attendance records in the month.
  Future<int> sumOvertimeMinutes({
    required String userId,
    required int month,
    required int year,
  }) async {
    final data = await _supabase
        .from('attendance_logs')
        .select('overtime_minutes')
        .eq('user_id', userId)
        .gte('attendance_date', _monthStart(month, year))
        .lte('attendance_date', _monthEnd(month, year));

    int total = 0;
    for (final row in List<Map<String, dynamic>>.from(data)) {
      total += (row['overtime_minutes'] ?? 0) as int;
    }
    return total;
  }

  /// Sum of work_points for the month. Each point = [workPointValue] Rp.
  Future<int> sumWorkPoints({
    required String userId,
    required int month,
    required int year,
  }) async {
    final data = await _supabase
        .from('attendance_logs')
        .select('work_points')
        .eq('user_id', userId)
        .gte('attendance_date', _monthStart(month, year))
        .lte('attendance_date', _monthEnd(month, year));

    int total = 0;
    for (final row in List<Map<String, dynamic>>.from(data)) {
      total += (row['work_points'] ?? 0) as int;
    }
    return total;
  }

  /// Counts approved leave days that fall within the given month.
  /// Cross-month leaves are clipped to month boundaries (not counted twice).
  Future<int> countApprovedLeaveDays({
    required String userId,
    required int month,
    required int year,
  }) async {
    final monthStart = DateTime(year, month, 1);
    final monthEnd = month == 12
        ? DateTime(year + 1, 1, 1).subtract(const Duration(days: 1))
        : DateTime(year, month + 1, 1).subtract(const Duration(days: 1));

    final data = await _supabase
        .from('leave_requests')
        .select('start_date, end_date')
        .eq('user_id', userId)
        .eq('status', 'approved')
        .lte('start_date', _monthEnd(month, year))
        .gte('end_date', _monthStart(month, year));

    int total = 0;
    for (final row in List<Map<String, dynamic>>.from(data)) {
      final leaveStart = DateTime.parse(row['start_date'] as String);
      final leaveEnd = DateTime.parse(row['end_date'] as String);

      // Clip to this month's boundaries so cross-month leaves aren't double-counted
      final overlapStart =
          leaveStart.isBefore(monthStart) ? monthStart : leaveStart;
      final overlapEnd = leaveEnd.isAfter(monthEnd) ? monthEnd : leaveEnd;

      final days = overlapEnd.difference(overlapStart).inDays + 1;
      if (days > 0) total += days;
    }
    return total;
  }

  int calculateAlphaDays({required int presentDays, required int leaveDays}) {
    const workingDays = 22;
    final alpha = workingDays - presentDays - leaveDays;
    return alpha < 0 ? 0 : alpha;
  }

  /// Generates or regenerates payroll for all employees whose contracts are
  /// still active as of the first day of the target month.
  ///
  /// DB migration required before incentive_pay is stored:
  ///   ALTER TABLE payrolls ADD COLUMN IF NOT EXISTS incentive_pay INTEGER DEFAULT 0;
  Future<void> generatePayrollForAllEmployees({
    required int month,
    required int year,
    int bonus = 0,
    int pph21 = 0,
    int alphaDeductionPerDay = 50000,
    String notes = 'Generated by KORSA',
  }) async {
    final admin = _supabase.auth.currentUser;
    if (admin == null) throw Exception('Admin belum login');

    final employees = await _supabase
        .from('profiles')
        .select('id, full_name, role, department, position, contract_end')
        .eq('role', 'employee');

    final firstDayOfMonth = DateTime(year, month, 1);

    // Only process employees whose contract hasn't expired before this month
    final activeEmployees =
        List<Map<String, dynamic>>.from(employees).where((emp) {
      final contractEnd = emp['contract_end'] as String?;
      if (contractEnd == null) return true; // permanent — no expiry
      return !DateTime.parse(contractEnd).isBefore(firstDayOfMonth);
    }).toList();

    await Future.wait(
      activeEmployees.map((employee) async {
        final userId = employee['id'].toString();
        final position = (employee['position'] ?? '').toString();
        final role = (employee['role'] ?? 'employee').toString();

        final counts = await Future.wait([
          countPresentDays(userId: userId, month: month, year: year),
          sumLateMinutes(userId: userId, month: month, year: year),
          sumOvertimeMinutes(userId: userId, month: month, year: year),
          countApprovedLeaveDays(userId: userId, month: month, year: year),
          sumWorkPoints(userId: userId, month: month, year: year),
        ]);

        final presentDays = counts[0];
        final totalLateMinutes = counts[1];
        final totalOvertimeMinutes = counts[2];
        final leaveDays = counts[3];
        final totalWorkPoints = counts[4];

        final alphaDays = calculateAlphaDays(
          presentDays: presentDays,
          leaveDays: leaveDays,
        );
        final positionAllowance = positionAllowanceFor(position, role);
        final attendanceAllowance = calculateAttendanceAllowance(presentDays);

        final lateDeduction = totalLateMinutes * lateDeductionPerMinute;
        final overtimePay =
            (totalOvertimeMinutes / 60 * overtimeRatePerHour).round();
        final incentivePay = totalWorkPoints * workPointValue;

        final totalIncome = baseSalary +
            attendanceAllowance +
            positionAllowance +
            defaultTransportAllowance +
            defaultMealAllowance +
            overtimePay +
            incentivePay +
            bonus;

        final alphaPotongan = alphaDays * alphaDeductionPerDay;
        final totalDeduction = lateDeduction + alphaPotongan + pph21;
        final takeHomePay = totalIncome - totalDeduction;
        final now = DateTime.now();

        final payload = <String, dynamic>{
          'user_id': userId,
          'month': month,
          'year': year,
          'base_salary': baseSalary,
          'attendance_allowance': attendanceAllowance,
          'position_allowance': positionAllowance,
          'transport_allowance': defaultTransportAllowance,
          'meal_allowance': defaultMealAllowance,
          'overtime_pay': overtimePay,
          'incentive_pay': incentivePay,
          'bonus': bonus,
          'late_deduction': lateDeduction,
          'alpha_deduction': alphaPotongan,
          'leave_days': leaveDays,
          'alpha_days': alphaDays,
          'pph21': pph21,
          'present_days': presentDays,
          'total_income': totalIncome,
          'total_deduction': totalDeduction,
          'take_home_pay': takeHomePay,
          'company_total_cost': totalIncome,
          'generated_by': admin.id,
          'notes': notes,
          'updated_at': now.toIso8601String(),
        };

        // Check first so that created_at is preserved on re-generate
        final existing = await _supabase
            .from('payrolls')
            .select('id')
            .eq('user_id', userId)
            .eq('month', month)
            .eq('year', year)
            .maybeSingle();

        if (existing == null) {
          await _supabase.from('payrolls').insert({
            ...payload,
            'created_at': now.toIso8601String(),
          });
        } else {
          await _supabase
              .from('payrolls')
              .update(payload)
              .eq('user_id', userId)
              .eq('month', month)
              .eq('year', year);
        }
      }),
    );
  }

  // ── Date helpers ─────────────────────────────────────────────────────────────

  String _monthStart(int month, int year) =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-01';

  String _monthEnd(int month, int year) {
    final last = month == 12
        ? DateTime(year + 1, 1, 1).subtract(const Duration(days: 1))
        : DateTime(year, month + 1, 1).subtract(const Duration(days: 1));
    return last.toIso8601String().split('T').first;
  }
}
