import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationCenterService {
  NotificationCenterService._();
  static final NotificationCenterService instance = NotificationCenterService._();

  final _supabase = Supabase.instance.client;

  // ── Admin helpers ──────────────────────────────────────────────────────────

  Future<List<String>> getAdminIds() async {
    try {
      final data = await _supabase
          .from('profiles')
          .select('id')
          .eq('role', 'admin');
      return List<Map<String, dynamic>>.from(data)
          .map((a) => a['id'] as String)
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ── Save ───────────────────────────────────────────────────────────────────

  Future<void> saveNotification({
    required String userId,
    required String title,
    required String body,
    String type = 'general',
    Map<String, dynamic>? data,
  }) async {
    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'body': body,
        'type': type,
        'is_read': false,
        'data': data ?? {},
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {
      // Notifications are non-critical; never crash the main flow.
    }
  }

  Future<void> saveForCurrentUser({
    required String title,
    required String body,
    String type = 'general',
    Map<String, dynamic>? data,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    await saveNotification(
      userId: user.id,
      title: title,
      body: body,
      type: type,
      data: data,
    );
  }

  Future<void> saveForAdmins({
    required String title,
    required String body,
    String type = 'general',
    Map<String, dynamic>? data,
  }) async {
    final adminIds = await getAdminIds();
    for (final id in adminIds) {
      await saveNotification(
        userId: id,
        title: title,
        body: body,
        type: type,
        data: data,
      );
    }
  }

  // ── Read ───────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getMyNotifications() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    final data = await _supabase
        .from('notifications')
        .select()
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(100);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<int> getUnreadCount() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return 0;

      final data = await _supabase
          .from('notifications')
          .select('id')
          .eq('user_id', user.id)
          .eq('is_read', false);

      return (data as List).length;
    } catch (_) {
      return 0;
    }
  }

  // ── Update ─────────────────────────────────────────────────────────────────

  Future<void> markAsRead(String notificationId) async {
    await _supabase
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId);
  }

  Future<void> markAllAsRead() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    await _supabase
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', user.id)
        .eq('is_read', false);
  }

  // ── Delete ─────────────────────────────────────────────────────────────────

  Future<void> deleteNotification(String notificationId) async {
    await _supabase
        .from('notifications')
        .delete()
        .eq('id', notificationId);
  }

  Future<void> deleteAllRead() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    await _supabase
        .from('notifications')
        .delete()
        .eq('user_id', user.id)
        .eq('is_read', true);
  }
}
