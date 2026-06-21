import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileService {
  final _supabase = Supabase.instance.client;

  // ── Update data pribadi ──────────────────────────────────────────────────────

  Future<void> updateProfile({
    required String fullName,
    required String phoneNumber,
    required String address,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    await _supabase.from('profiles').update({
      'full_name': fullName.trim(),
      'phone_number': phoneNumber.trim(),
      'address': address.trim(),
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', user.id);
  }

  // ── Ubah password (verifikasi password lama terlebih dahulu) ─────────────────

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null || user.email == null) throw Exception('User belum login');

    try {
      await _supabase.auth.signInWithPassword(
        email: user.email!,
        password: oldPassword,
      );
    } on AuthException {
      throw Exception('Password lama salah');
    }

    await _supabase.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }

  // ── Upload foto profil ke Supabase Storage bucket 'avatars' ─────────────────
  // Menyimpan URL (dengan cache-buster) ke tabel profiles.
  // Mengembalikan URL yang siap dipakai untuk ditampilkan langsung.

  Future<String> uploadAvatar({
    required Uint8List bytes,
    required String extension, // 'jpg' atau 'png'
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    final path = '${user.id}/avatar.$extension';

    await _supabase.storage.from('avatars').uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(
        contentType: 'image/$extension',
        upsert: true,
      ),
    );

    final baseUrl = _supabase.storage.from('avatars').getPublicUrl(path);
    // Append timestamp so repeated uploads bypass CDN cache
    final url = '$baseUrl?t=${DateTime.now().millisecondsSinceEpoch}';

    await _supabase.from('profiles').update({
      'avatar_url': url,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', user.id);

    return url;
  }

  // ── Hapus foto profil dari Storage dan reset avatar_url ke null ──────────────
  // Mencoba semua kemungkinan ekstensi karena user bisa ganti format antar upload.

  Future<void> deleteAvatar() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User belum login');

    for (final ext in ['jpg', 'jpeg', 'png']) {
      try {
        await _supabase.storage
            .from('avatars')
            .remove(['${user.id}/avatar.$ext']);
      } catch (_) {
        // File tidak ada dengan ekstensi ini — abaikan
      }
    }

    await _supabase.from('profiles').update({
      'avatar_url': null,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', user.id);
  }
}
