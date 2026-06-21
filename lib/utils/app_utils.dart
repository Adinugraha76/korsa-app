/// Utilitas bersama — formatting dan helper umum.
class AppUtils {
  AppUtils._();

  static const List<String> _monthNames = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
    'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
  ];

  /// Format angka ke format mata uang Rupiah. Contoh: 3200000 → "Rp 3.200.000"
  static String formatCurrency(num value) {
    final number = value.toInt().toString();
    final buffer = StringBuffer();
    int count = 0;

    for (int i = number.length - 1; i >= 0; i--) {
      buffer.write(number[i]);
      count++;
      if (count % 3 == 0 && i != 0) {
        buffer.write('.');
      }
    }

    return 'Rp ${buffer.toString().split('').reversed.join()}';
  }

  /// Nama bulan dari angka 1–12. Contoh: 6 → "Juni"
  static String monthName(int month) {
    if (month < 1 || month > 12) return '-';
    return _monthNames[month - 1];
  }

  /// Salam sesuai jam lokal.
  static String greeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Selamat pagi';
    if (hour < 15) return 'Selamat siang';
    if (hour < 18) return 'Selamat sore';
    return 'Selamat malam';
  }

  /// Format tanggal dari dynamic value (String ISO / DateTime). Contoh: "2024-06-01" → "01/06/2024"
  static String formatDate(dynamic value) {
    if (value == null) return '-';
    try {
      final dt = DateTime.parse(value.toString());
      return '${dt.day.toString().padLeft(2, '0')}/'
          '${dt.month.toString().padLeft(2, '0')}/'
          '${dt.year}';
    } catch (_) {
      return '-';
    }
  }
}
