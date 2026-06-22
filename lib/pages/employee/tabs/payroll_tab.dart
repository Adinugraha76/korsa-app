import 'package:flutter/material.dart';

import '../../../services/payroll_pdf_service.dart';
import '../../../services/payroll_service.dart';
import '../../../utils/app_utils.dart';
import '../../../utils/error_handler.dart';

class PayrollTab extends StatefulWidget {
  const PayrollTab({super.key});

  @override
  State<PayrollTab> createState() => _PayrollTabState();
}

class _PayrollTabState extends State<PayrollTab> {
  final PayrollService payrollService = PayrollService();

  bool isLoading = true;
  List<Map<String, dynamic>> payrolls = [];

  @override
  void initState() {
    super.initState();
    _loadPayrolls();
  }

  Future<void> _loadPayrolls() async {
    try {
      setState(() {
        isLoading = true;
      });

      final data = await payrollService.getMyPayrolls();

      if (!mounted) return;
      setState(() {
        payrolls = data;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ErrorHandler.getMessage(e)),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  int _toInt(dynamic value, [int fallback = 0]) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value.toString()) ?? fallback;
  }

  String _formatCurrency(num value) => AppUtils.formatCurrency(value);

  String _monthName(int month) => AppUtils.monthName(month);

  Widget _salaryCard({
    required String title,
    required String value,
    required Color color,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.payments_rounded, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, dynamic value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            _formatCurrency(_toInt(value)),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        backgroundColor: const Color(0xFFF4F7FB),
        appBar: AppBar(
          title: const Text(
            'Slip Gaji',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          centerTitle: true,
          backgroundColor: const Color(0xFFF4F7FB),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (payrolls.isEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFFF4F7FB),
        appBar: AppBar(
          title: const Text(
            'Slip Gaji',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          centerTitle: true,
          backgroundColor: const Color(0xFFF4F7FB),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          actions: [
            IconButton(
              onPressed: _loadPayrolls,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: const Center(
          child: Text('Belum ada slip gaji', style: TextStyle(fontSize: 16)),
        ),
      );
    }

    final latest = payrolls.first;
    final latestMonth = _toInt(latest['month']);
    final latestYear = _toInt(latest['year']);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Slip Gaji',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _loadPayrolls,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                    ),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Slip Gaji Digital',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Periode ${_monthName(latestMonth)} $latestYear',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _salaryCard(
                  title: 'Take Home Pay',
                  value: _formatCurrency(_toInt(latest['take_home_pay'])),
                  color: Colors.green,
                ),
                const SizedBox(height: 14),
                _salaryCard(
                  title: 'Pendapatan Total',
                  value: _formatCurrency(_toInt(latest['total_income'])),
                  color: Colors.blue,
                ),
                const SizedBox(height: 14),
                _salaryCard(
                  title: 'Potongan Total',
                  value: _formatCurrency(_toInt(latest['total_deduction'])),
                  color: Colors.red,
                ),
                const SizedBox(height: 22),
                const Text(
                  'Rincian Payroll Terbaru',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      _detailRow('Gaji Pokok', latest['base_salary']),
                      _detailRow(
                        'Tunjangan Kehadiran',
                        latest['attendance_allowance'],
                      ),
                      _detailRow(
                        'Tunjangan Jabatan',
                        latest['position_allowance'],
                      ),
                      _detailRow('Transport', latest['transport_allowance']),
                      _detailRow('Makan', latest['meal_allowance']),
                      _detailRow('Lembur', latest['overtime_pay']),
                      _detailRow('Insentif Poin', latest['incentive_pay']),
                      _detailRow('Bonus', latest['bonus']),
                      _detailRow('Potongan Telat', latest['late_deduction']),
                      _detailRow('Potongan Alpha', latest['alpha_deduction']),
                      _detailRow('PPh21', latest['pph21']),
                      const Divider(height: 24),
                      _detailRow('Pendapatan Total', latest['total_income']),
                      _detailRow('Potongan Total', latest['total_deduction']),
                      _detailRow('Take Home Pay', latest['take_home_pay']),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Riwayat Payroll',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                ...payrolls.map((item) {
                  final month = _toInt(item['month']);
                  final year = _toInt(item['year']);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFEFF6FF),
                        child: Icon(
                          Icons.receipt_long_rounded,
                          color: Colors.blue,
                        ),
                      ),
                      title: Text(
                        '${_monthName(month)} $year',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'THP: ${_formatCurrency(_toInt(item['take_home_pay']))}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _formatCurrency(_toInt(item['total_income'])),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),

                          IconButton(
                            icon: const Icon(
                              Icons.picture_as_pdf,
                              color: Colors.red,
                            ),
                            onPressed: () async {
                              await PayrollPdfService.generateSlip(
                                payroll: item,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
