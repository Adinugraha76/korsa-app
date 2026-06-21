import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../utils/app_utils.dart';

class PayrollPdfService {
  static Future<void> generateSlip({
    required Map<String, dynamic> payroll,
  }) async {
    final pdf = pw.Document();

    final employee = payroll['employee'] as Map<String, dynamic>?;
    final employeeName = employee?['full_name'] ?? '-';
    final department = employee?['department'] ?? '-';
    final position = employee?['position'] ?? '-';

    String formatCurrency(dynamic value) =>
        AppUtils.formatCurrency((value ?? 0) as num);

    pdf.addPage(
      pw.Page(
        build: (context) {
          return pw.Padding(
            padding: const pw.EdgeInsets.all(20),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'PT MENYALA ABANGKU',
                  style: pw.TextStyle(
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),

                pw.SizedBox(height: 4),

                pw.Text('SLIP GAJI KARYAWAN'),

                pw.Divider(),

                pw.SizedBox(height: 12),

                // ── Identitas karyawan ──────────────────────────────────
                _row('Nama Karyawan', employeeName),
                _row('Departemen', department),
                _row('Jabatan', position),
                _row('Periode', '${payroll['month']}/${payroll['year']}'),

                pw.SizedBox(height: 16),

                pw.Text(
                  'RINCIAN PENDAPATAN',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),

                pw.SizedBox(height: 10),

                _row('Gaji Pokok', formatCurrency(payroll['base_salary'])),

                _row(
                  'Tunjangan Kehadiran',
                  formatCurrency(payroll['attendance_allowance']),
                ),

                _row(
                  'Tunjangan Jabatan',
                  formatCurrency(payroll['position_allowance']),
                ),

                _row(
                  'Transport',
                  formatCurrency(payroll['transport_allowance']),
                ),

                _row('Makan', formatCurrency(payroll['meal_allowance'])),

                _row('Lembur', formatCurrency(payroll['overtime_pay'])),

                _row(
                  'Insentif Poin',
                  formatCurrency(payroll['incentive_pay']),
                ),

                _row('Bonus', formatCurrency(payroll['bonus'])),

                pw.Divider(),

                pw.Text(
                  'POTONGAN',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),

                pw.SizedBox(height: 10),

                _row(
                  'Potongan Telat',
                  formatCurrency(payroll['late_deduction']),
                ),

                _row(
                  'Potongan Alpha',
                  formatCurrency(payroll['alpha_deduction']),
                ),

                _row('PPh21', formatCurrency(payroll['pph21'])),

                pw.Divider(),

                _row(
                  'Pendapatan Total',
                  formatCurrency(payroll['total_income']),
                ),

                _row(
                  'Potongan Total',
                  formatCurrency(payroll['total_deduction']),
                ),

                pw.SizedBox(height: 15),

                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  color: PdfColors.green100,
                  child: _row(
                    'TAKE HOME PAY',
                    formatCurrency(payroll['take_home_pay']),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }

  static pw.Widget _row(String title, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [pw.Text(title), pw.Text(value)],
      ),
    );
  }
}
