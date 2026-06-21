import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../utils/app_utils.dart';

class AttendancePdfService {
  AttendancePdfService._();
  static final AttendancePdfService instance = AttendancePdfService._();

  Future<void> generateAndPrint({
    required List<Map<String, dynamic>> records,
    required Map<String, int> summary,
    required String period,
    String companyName = 'PT KORSA',
  }) async {
    final pdf = pw.Document();
    final printDate = AppUtils.formatDate(DateTime.now().toIso8601String());

    pdf.addPage(
      pw.MultiPage(
        pageTheme: const pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        ),
        header: (ctx) => _buildHeader(companyName, printDate, period),
        footer: (ctx) => _buildFooter(ctx),
        build: (ctx) => [
          pw.SizedBox(height: 12),
          _buildSummaryBox(summary),
          pw.SizedBox(height: 14),
          _buildTable(records),
        ],
      ),
    );

    await Printing.layoutPdf(
      onLayout: (_) async => pdf.save(),
    );
  }

  // ── Header ──────────────────────────────────────────────────────────────────

  pw.Widget _buildHeader(
    String companyName,
    String printDate,
    String period,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  companyName,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blueGrey800,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'LAPORAN RIWAYAT ABSENSI KARYAWAN',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue800,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'Tanggal Cetak: $printDate',
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Periode: $period',
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Divider(thickness: 1.5, color: PdfColors.blue800),
        pw.SizedBox(height: 4),
      ],
    );
  }

  // ── Footer ──────────────────────────────────────────────────────────────────

  pw.Widget _buildFooter(pw.Context ctx) {
    return pw.Column(
      children: [
        pw.Divider(color: PdfColors.grey400),
        pw.SizedBox(height: 3),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Dicetak otomatis oleh Sistem KORSA HRIS',
              style: const pw.TextStyle(
                fontSize: 7,
                color: PdfColors.grey500,
              ),
            ),
            pw.Text(
              'Hal. ${ctx.pageNumber} / ${ctx.pagesCount}',
              style: const pw.TextStyle(
                fontSize: 7,
                color: PdfColors.grey500,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Summary Box ─────────────────────────────────────────────────────────────

  pw.Widget _buildSummaryBox(Map<String, int> summary) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.blue50,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(color: PdfColors.blue200, width: 0.8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'REKAP KEHADIRAN',
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blue800,
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              _summaryItem(
                'Total Hadir',
                summary['hadir'] ?? 0,
                PdfColors.green700,
              ),
              _summaryItem(
                'Terlambat',
                summary['terlambat'] ?? 0,
                PdfColors.amber700,
              ),
              _summaryItem(
                'Cuti / Izin',
                summary['cuti'] ?? 0,
                PdfColors.blue700,
              ),
              _summaryItem(
                'Lembur',
                summary['lembur'] ?? 0,
                PdfColors.deepPurple700,
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _summaryItem(String label, int value, PdfColor color) {
    return pw.Column(
      children: [
        pw.Text(
          value.toString(),
          style: pw.TextStyle(
            fontSize: 22,
            fontWeight: pw.FontWeight.bold,
            color: color,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
      ],
    );
  }

  // ── Data Table ──────────────────────────────────────────────────────────────

  pw.Widget _buildTable(List<Map<String, dynamic>> records) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.4),
      columnWidths: {
        0: const pw.FlexColumnWidth(2.4), // Nama
        1: const pw.FlexColumnWidth(1.6), // Departemen
        2: const pw.FlexColumnWidth(1.3), // Tanggal
        3: const pw.FlexColumnWidth(1.1), // Check In
        4: const pw.FlexColumnWidth(1.1), // Check Out
        5: const pw.FlexColumnWidth(1.2), // Status
        6: const pw.FlexColumnWidth(1.1), // Terlambat
        7: const pw.FlexColumnWidth(1.0), // Lembur
        8: const pw.FlexColumnWidth(0.7), // Poin
      },
      children: [
        _tableHeader(),
        ...records.asMap().entries.map((e) => _tableRow(e.key, e.value)),
      ],
    );
  }

  pw.TableRow _tableHeader() {
    const headers = [
      'Nama / Jabatan',
      'Departemen',
      'Tanggal',
      'Check In',
      'Check Out',
      'Status',
      'Terlambat',
      'Lembur',
      'Poin',
    ];
    return pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
      children: headers
          .map(
            (h) => pw.Padding(
              padding: const pw.EdgeInsets.symmetric(
                vertical: 5,
                horizontal: 4,
              ),
              child: pw.Text(
                h,
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
                textAlign: pw.TextAlign.center,
              ),
            ),
          )
          .toList(),
    );
  }

  pw.TableRow _tableRow(int index, Map<String, dynamic> rec) {
    final bg = index % 2 == 0 ? PdfColors.white : PdfColors.grey100;
    final status = rec['status_kehadiran'] as String? ?? '-';
    final isLate = rec['is_late'] as bool? ?? false;
    final lateMin = rec['late_minutes'] as int? ?? 0;
    final overtimeMin = rec['overtime_minutes'] as int? ?? 0;
    final wp = rec['work_points'] as int? ?? 0;

    return pw.TableRow(
      decoration: pw.BoxDecoration(color: bg),
      children: [
        // Nama / Jabatan
        pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                rec['full_name'] as String? ?? '-',
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                rec['position'] as String? ?? '-',
                style: const pw.TextStyle(
                  fontSize: 7,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          ),
        ),
        _cell(rec['department'] as String? ?? '-'),
        _cell(AppUtils.formatDate(rec['attendance_date'])),
        _cell(_fmtTime(rec['check_in_time'])),
        _cell(_fmtTime(rec['check_out_time'])),
        // Status
        pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(
            status,
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: _statusColor(status),
            ),
            textAlign: pw.TextAlign.center,
          ),
        ),
        _cell(isLate ? '$lateMin mnt' : '-'),
        _cell(overtimeMin > 0 ? '$overtimeMin mnt' : '-'),
        _cell(wp > 0 ? wp.toString() : '0', align: pw.TextAlign.center),
      ],
    );
  }

  pw.Widget _cell(String text, {pw.TextAlign align = pw.TextAlign.left}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(4),
      child: pw.Text(
        text,
        style: const pw.TextStyle(fontSize: 8),
        textAlign: align,
      ),
    );
  }

  PdfColor _statusColor(String status) {
    switch (status) {
      case 'Hadir':
        return PdfColors.green700;
      case 'Terlambat':
        return PdfColors.amber800;
      case 'Cuti':
      case 'Izin':
      case 'Sakit':
        return PdfColors.blue700;
      default:
        return PdfColors.grey600;
    }
  }

  String _fmtTime(dynamic ts) {
    if (ts == null) return '-';
    try {
      final dt = DateTime.parse(ts.toString()).toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:'
          '${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '-';
    }
  }
}
