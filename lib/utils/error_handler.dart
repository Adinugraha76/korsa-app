import 'dart:io';

/// Translates raw exceptions (Supabase, Dart, HTTP) into user-friendly Indonesian messages.
///
/// Usage:
///   catch (e) {
///     _showMessage(ErrorHandler.getMessage(e), Colors.red);
///   }
class ErrorHandler {
  ErrorHandler._();

  static String getMessage(dynamic error) {
    final raw = error.toString().toLowerCase();

    // ── Network ──────────────────────────────────────────────────────────────
    if (error is SocketException || raw.contains('socketexception') ||
        raw.contains('failed host lookup') || raw.contains('network is unreachable')) {
      return 'Koneksi internet tidak tersedia';
    }
    if (raw.contains('timeout') || raw.contains('timed out')) {
      return 'Koneksi timeout, silakan coba lagi';
    }

    // ── Supabase Auth ─────────────────────────────────────────────────────────
    if (raw.contains('invalid login credentials') ||
        raw.contains('invalid_credentials') ||
        raw.contains('email or password')) {
      return 'Email atau password salah';
    }
    if (raw.contains('email not confirmed')) {
      return 'Email belum diverifikasi';
    }
    if (raw.contains('user not found') || raw.contains('email_not_found') ||
        raw.contains('email tidak terdaftar')) {
      return 'Email tidak terdaftar';
    }
    if (raw.contains('password lama salah')) {
      return 'Password lama yang Anda masukkan salah';
    }
    if (raw.contains('user belum login') || raw.contains('session_not_found') ||
        raw.contains('not authenticated')) {
      return 'Sesi Anda telah berakhir, silakan login kembali';
    }
    if (raw.contains('jwt') || raw.contains('invalid token') ||
        raw.contains('token expired')) {
      return 'Sesi tidak valid, silakan login kembali';
    }
    if (raw.contains('email sudah digunakan') ||
        raw.contains('already registered') || raw.contains('user_already_exists')) {
      return 'Email sudah terdaftar, gunakan email lain';
    }
    if (raw.contains('weak_password') || raw.contains('password should be at least')) {
      return 'Password terlalu lemah, gunakan minimal 6 karakter';
    }

    // ── Supabase PostgREST / Database ─────────────────────────────────────────
    if (raw.contains('pgrst200') || raw.contains('could not find a relationship')) {
      return 'Terjadi kesalahan konfigurasi database';
    }
    if (raw.contains('pgrst116') || raw.contains('more than one row')) {
      return 'Data duplikat ditemukan di server';
    }
    if (raw.contains('23505') || raw.contains('unique_violation') ||
        raw.contains('duplicate key')) {
      return 'Data sudah ada, tidak dapat disimpan dua kali';
    }
    if (raw.contains('23503') || raw.contains('foreign_key_violation')) {
      return 'Data terkait tidak ditemukan';
    }
    if (raw.contains('42501') || raw.contains('insufficient_privilege') ||
        raw.contains('permission denied')) {
      return 'Anda tidak memiliki izin untuk tindakan ini';
    }
    if (raw.contains('42p01') || raw.contains('does not exist')) {
      return 'Terjadi kesalahan sistem, hubungi administrator';
    }
    if (raw.contains('storage') || raw.contains('object not found') ||
        raw.contains('bucket')) {
      return 'Gagal mengakses penyimpanan file, silakan coba lagi';
    }
    if (raw.contains('file size') || raw.contains('too large') ||
        raw.contains('payload too large')) {
      return 'Ukuran file terlalu besar';
    }

    // ── HTTP status codes (edge functions, HTTP calls) ─────────────────────────
    if (raw.contains('401') || raw.contains('unauthorized')) {
      return 'Sesi telah berakhir, silakan login kembali';
    }
    if (raw.contains('403') || raw.contains('forbidden')) {
      return 'Akses ditolak';
    }
    if (raw.contains('404') || raw.contains('not found')) {
      return 'Data tidak ditemukan';
    }
    if (raw.contains('409') || raw.contains('conflict')) {
      return 'Data sudah ada, tidak dapat disimpan dua kali';
    }
    if (raw.contains('500') || raw.contains('internal server error') ||
        raw.contains('server error')) {
      return 'Terjadi gangguan server, silakan coba lagi';
    }
    if (raw.contains('503') || raw.contains('service unavailable')) {
      return 'Server sedang tidak tersedia, coba beberapa saat lagi';
    }

    // ── Attendance (exception code strings) ───────────────────────────────────
    if (raw.contains('already_had_break')) {
      return 'Anda sudah melakukan istirahat hari ini';
    }
    if (raw.contains('before_work_end')) {
      return 'Belum waktunya pulang kerja';
    }
    if (raw.contains('on_break')) {
      return 'Tidak bisa pulang saat sedang istirahat';
    }
    if (raw.contains('layanan lokasi belum aktif')) {
      return 'Aktifkan GPS terlebih dahulu';
    }
    if (raw.contains('izin lokasi ditolak permanen')) {
      return 'Izin lokasi ditolak permanen, aktifkan di pengaturan aplikasi';
    }
    if (raw.contains('izin lokasi ditolak')) {
      return 'Izin lokasi diperlukan untuk absensi';
    }
    if (raw.contains('check-in') || raw.contains('data check-in')) {
      return 'Data absensi tidak ditemukan, lakukan check-in terlebih dahulu';
    }

    // ── Profile / password ────────────────────────────────────────────────────
    if (raw.contains('password salah') || raw.contains('invalid password')) {
      return 'Password lama yang Anda masukkan salah';
    }

    // ── Role / akun ───────────────────────────────────────────────────────────
    if (raw.contains('role user belum diatur') || raw.contains('role tidak ditemukan')) {
      return 'Akun belum dikonfigurasi, hubungi administrator';
    }
    if (raw.contains('user tidak ditemukan')) {
      return 'Akun tidak ditemukan';
    }
    if (raw.contains('admin belum login')) {
      return 'Sesi admin telah berakhir, silakan login kembali';
    }

    // ── Karyawan / employee service ───────────────────────────────────────────
    if (raw.contains('email already in use') || raw.contains('already exists')) {
      return 'Email sudah digunakan oleh karyawan lain';
    }

    // ── Payroll ───────────────────────────────────────────────────────────────
    if (raw.contains('column') && raw.contains('incentive_pay')) {
      return 'Kolom incentive_pay belum ada di database. Jalankan migrasi SQL terlebih dahulu';
    }

    // ── Format ────────────────────────────────────────────────────────────────
    if (raw.contains('formatexception') || raw.contains('invalid format')) {
      return 'Format data tidak valid';
    }

    // ── Generic fallback ──────────────────────────────────────────────────────
    return 'Terjadi kesalahan, silakan coba lagi';
  }
}
