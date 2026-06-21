import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'notification_service.dart';

class LeaveApprovalItem {
  final String id;
  final String userId;
  final String fullName;
  final String department;
  final String position;
  final String leaveType;
  final String startDate;
  final String endDate;
  final int daysCount;
  final String reason;
  final String status;

  LeaveApprovalItem({
    required this.id,
    required this.userId,
    required this.fullName,
    required this.department,
    required this.position,
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    required this.daysCount,
    required this.reason,
    required this.status,
  });
}

class LeaveApprovalService {
  final _supabase = Supabase.instance.client;

  Future<List<LeaveApprovalItem>> getPendingRequests() async {
    // Step 1: Fetch leave requests — no FK join to avoid PGRST200
    final requestsRaw = await _supabase
        .from('leave_requests')
        .select('id, user_id, leave_type, start_date, end_date, days_count, reason, status, created_at')
        .eq('status', 'pending')
        .order('created_at', ascending: false);

    final requests = List<Map<String, dynamic>>.from(requestsRaw);
    debugPrint('LeaveApprovalService: fetched ${requests.length} pending requests');

    if (requests.isEmpty) return [];

    // Step 2: Collect unique user IDs, then fetch profiles in one query
    final userIds = requests.map((r) => r['user_id'] as String).toSet().toList();

    final profilesRaw = await _supabase
        .from('profiles')
        .select('id, full_name, department, position')
        .inFilter('id', userIds);

    final profiles = List<Map<String, dynamic>>.from(profilesRaw);
    debugPrint('LeaveApprovalService: fetched ${profiles.length} profiles');

    // Step 3: Build lookup map and merge
    final profileMap = <String, Map<String, dynamic>>{
      for (final p in profiles) p['id'] as String: p,
    };

    return requests.map<LeaveApprovalItem>((item) {
      final profile = profileMap[item['user_id'] as String];
      return LeaveApprovalItem(
        id: item['id'] as String,
        userId: item['user_id'] as String,
        fullName: profile?['full_name'] as String? ?? 'Unknown',
        department: profile?['department'] as String? ?? '-',
        position: profile?['position'] as String? ?? '-',
        leaveType: item['leave_type'] as String? ?? '-',
        startDate: item['start_date'] as String? ?? '-',
        endDate: item['end_date'] as String? ?? '-',
        daysCount: item['days_count'] as int? ?? 0,
        reason: item['reason'] as String? ?? '-',
        status: item['status'] as String? ?? 'pending',
      );
    }).toList();
  }

  Future<void> approveRequest(String requestId) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    // Ambil detail sebelum approve untuk notifikasi
    final req = await _supabase
        .from('leave_requests')
        .select('user_id, leave_type, start_date, end_date')
        .eq('id', requestId)
        .maybeSingle();

    await _supabase.rpc(
      'approve_leave_request',
      params: {'p_request_id': requestId, 'p_approved_by': user.id},
    );

    if (req != null) {
      _notifyLeaveApproved(req);
    }
  }

  Future<void> rejectRequest(String requestId) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    final req = await _supabase
        .from('leave_requests')
        .select('user_id, leave_type, start_date, end_date')
        .eq('id', requestId)
        .maybeSingle();

    await _supabase.rpc(
      'reject_leave_request',
      params: {'p_request_id': requestId, 'p_rejected_by': user.id},
    );

    if (req != null) {
      _notifyLeaveRejected(req);
    }
  }

  void _notifyLeaveApproved(Map<String, dynamic> req) {
    final period = '${req['start_date']} s/d ${req['end_date']}';
    NotificationService.instance.showLeaveApprovedNotification(
      userId: req['user_id'] as String,
      leaveType: req['leave_type'] as String? ?? 'Cuti',
      period: period,
    );
  }

  void _notifyLeaveRejected(Map<String, dynamic> req) {
    final period = '${req['start_date']} s/d ${req['end_date']}';
    NotificationService.instance.showLeaveRejectedNotification(
      userId: req['user_id'] as String,
      leaveType: req['leave_type'] as String? ?? 'Cuti',
      period: period,
    );
  }
}
