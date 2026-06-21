import 'package:supabase_flutter/supabase_flutter.dart';
import 'notification_service.dart';

class LeaveService {
  final _supabase = Supabase.instance.client;

  Future<Map<String, dynamic>?> getMyProfile() async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      throw Exception('User belum login');
    }

    final data = await _supabase
        .from('profiles')
        .select(
          'id, full_name, role, department, position, leave_balance, contract_start, contract_end',
        )
        .eq('id', user.id)
        .maybeSingle();

    return data;
  }

  Future<List<Map<String, dynamic>>> getMyLeaveRequests() async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      throw Exception('User belum login');
    }

    final data = await _supabase
        .from('leave_requests')
        .select()
        .eq('user_id', user.id)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<void> submitLeaveRequest({
    required String leaveType,
    required DateTime startDate,
    required DateTime endDate,
    required String reason,
    required int daysCount,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      throw Exception('User belum login');
    }

    final startStr = startDate.toIso8601String().split('T').first;
    final endStr = endDate.toIso8601String().split('T').first;

    await _supabase.from('leave_requests').insert({
      'user_id': user.id,
      'leave_type': leaveType,
      'start_date': startStr,
      'end_date': endStr,
      'reason': reason,
      'days_count': daysCount,
      'status': 'pending',
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });

    // Notify HRD admins (fire-and-forget)
    _notifyAdmins(user.id, leaveType, startStr, endStr);
  }

  void _notifyAdmins(
    String userId,
    String leaveType,
    String startStr,
    String endStr,
  ) async {
    try {
      final profile = await _supabase
          .from('profiles')
          .select('full_name')
          .eq('id', userId)
          .maybeSingle();
      final name = (profile?['full_name'] as String?) ?? 'Karyawan';
      await NotificationService.instance.notifyAdminsNewLeaveRequest(
        employeeName: name,
        leaveType: leaveType,
        period: '$startStr s/d $endStr',
      );
    } catch (_) {}
  }

  int calculateDaysCount(DateTime startDate, DateTime endDate) {
    return endDate.difference(startDate).inDays + 1;
  }
}
