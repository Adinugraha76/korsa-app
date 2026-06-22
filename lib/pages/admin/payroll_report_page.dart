import 'package:flutter/material.dart';

import '../../services/payroll_service.dart';
import '../../utils/app_utils.dart';
import '../../utils/error_handler.dart';

class PayrollReportPage extends StatefulWidget {
  const PayrollReportPage({super.key});

  @override
  State<PayrollReportPage> createState() => _PayrollReportPageState();
}

class _PayrollReportPageState extends State<PayrollReportPage> {
  final PayrollService payrollService = PayrollService();

  bool isLoading = true;
  bool isGenerating = false;
  List<Map<String, dynamic>> payrolls = [];

  int selectedMonth = DateTime.now().month;
  int selectedYear = DateTime.now().year;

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

      final data = await payrollService.getAllPayrolls();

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

  Future<void> _showGenerateDialog() async {
    final bonusCtrl = TextEditingController(text: '0');
    final pph21Ctrl = TextEditingController(text: '0');
    final alphaCtrl = TextEditingController(text: '50000');

    void disposeAll() {
      bonusCtrl.dispose();
      pph21Ctrl.dispose();
      alphaCtrl.dispose();
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Generate Payroll ${_monthName(selectedMonth)} $selectedYear',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Data yang sudah ada akan ditimpa. Lembur dan potongan terlambat dihitung otomatis dari data absensi.',
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              _inputField(bonusCtrl, 'Bonus (Rp)'),
              const SizedBox(height: 10),
              _inputField(pph21Ctrl, 'PPh21 (Rp)'),
              const SizedBox(height: 10),
              _inputField(alphaCtrl, 'Potongan Alpha/hari (Rp)'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Generate',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      disposeAll();
      return;
    }

    final bonus = int.tryParse(bonusCtrl.text.trim()) ?? 0;
    final pph21 = int.tryParse(pph21Ctrl.text.trim()) ?? 0;
    final alphaPerDay = int.tryParse(alphaCtrl.text.trim()) ?? 50000;
    disposeAll();

    await _generatePayroll(
      bonus: bonus,
      pph21: pph21,
      alphaDeductionPerDay: alphaPerDay,
    );
  }

  TextField _inputField(TextEditingController ctrl, String label) {
    return TextField(
      controller: ctrl,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  Future<void> _generatePayroll({
    int bonus = 0,
    int pph21 = 0,
    int alphaDeductionPerDay = 50000,
  }) async {
    try {
      setState(() => isGenerating = true);

      await payrollService.generatePayrollForAllEmployees(
        month: selectedMonth,
        year: selectedYear,
        bonus: bonus,
        pph21: pph21,
        alphaDeductionPerDay: alphaDeductionPerDay,
      );

      if (!mounted) return;
      await _loadPayrolls();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Payroll berhasil digenerate'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ErrorHandler.getMessage(e)),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => isGenerating = false);
    }
  }

  String _monthName(int month) => AppUtils.monthName(month);

  String _formatCurrency(num value) => AppUtils.formatCurrency(value);

  @override
  Widget build(BuildContext context) {
    final currentPayrolls = payrolls.where((p) {
      return p['month'] == selectedMonth && p['year'] == selectedYear;
    }).toList();

    final totalCompanyCost = currentPayrolls.fold<int>(
      0,
      (sum, item) => sum + (item['company_total_cost'] ?? 0) as int,
    );

    final totalTakeHome = currentPayrolls.fold<int>(
      0,
      (sum, item) => sum + (item['take_home_pay'] ?? 0) as int,
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Payroll Report',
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isGenerating ? null : _showGenerateDialog,
        icon: isGenerating
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.playlist_add_check_rounded),
        label: Text(isGenerating ? 'Generating...' : 'Generate Payroll'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 90),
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
                      colors: [Color(0xFF0F766E), Color(0xFF115E59)],
                    ),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                          Icons.payments_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Payroll perusahaan',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Generate dan pantau payroll karyawan secara bulanan.',
                              style: TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                Row(
                  children: [
                    Expanded(
                      child: _summaryCard(
                        title: 'Total Cost',
                        value: _formatCurrency(totalCompanyCost),
                        icon: Icons.business_center_rounded,
                        color: Colors.purple,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _summaryCard(
                        title: 'Take Home Pay',
                        value: _formatCurrency(totalTakeHome),
                        icon: Icons.account_balance_wallet_rounded,
                        color: Colors.green,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: selectedMonth,
                          decoration: const InputDecoration(
                            labelText: 'Bulan',
                            border: OutlineInputBorder(),
                          ),
                          items: List.generate(12, (index) {
                            final month = index + 1;
                            return DropdownMenuItem(
                              value: month,
                              child: Text(_monthName(month)),
                            );
                          }),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() {
                                selectedMonth = value;
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          initialValue: selectedYear.toString(),
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Tahun',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) {
                            final year = int.tryParse(value);
                            if (year != null) {
                              setState(() {
                                selectedYear = year;
                              });
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),
                const Text(
                  'Daftar Payroll',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),

                if (isLoading)
                  const Padding(
                    padding: EdgeInsets.only(top: 50),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (currentPayrolls.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 50),
                    child: Center(
                      child: Text(
                        'Belum ada payroll untuk periode ini',
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                  )
                else
                  ...currentPayrolls.map((item) {
                    final employee = item['employee'] as Map<String, dynamic>?;
                    final fullName = employee?['full_name'] ?? 'Unknown';
                    final department = employee?['department'] ?? '-';
                    final position = employee?['position'] ?? '-';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(top: 12),
                        title: Text(
                          fullName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        subtitle: Text('$department • $position'),
                        trailing: Text(
                          _formatCurrency(item['take_home_pay'] ?? 0),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Colors.green,
                          ),
                        ),
                        children: [
                          _detailRow('Gaji Pokok', item['base_salary']),
                          _detailRow(
                            'Tunjangan Kehadiran',
                            item['attendance_allowance'],
                          ),
                          _detailRow(
                            'Tunjangan Jabatan',
                            item['position_allowance'],
                          ),
                          _detailRow('Transport', item['transport_allowance']),
                          _detailRow('Makan', item['meal_allowance']),
                          _detailRow('Lembur', item['overtime_pay']),
                          _detailRow('Insentif Poin', item['incentive_pay']),
                          _detailRow('Bonus', item['bonus']),
                          _detailRow('Potongan Telat', item['late_deduction']),
                          _detailRow('Potongan Alpha', item['alpha_deduction']),
                          _detailRow('PPh21', item['pph21']),
                          const Divider(height: 20),
                          _detailRow('Pendapatan Total', item['total_income']),
                          _detailRow('Potongan Total', item['total_deduction']),
                          _detailRow('Take Home Pay', item['take_home_pay']),
                        ],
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

  Widget _summaryCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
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
            _formatCurrency((value ?? 0) as num),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
