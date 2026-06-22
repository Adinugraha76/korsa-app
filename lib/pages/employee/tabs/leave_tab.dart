import 'package:flutter/material.dart';

import '../../../services/leave_service.dart';
import '../../../utils/app_utils.dart';
import '../../../utils/error_handler.dart';

class LeaveTab extends StatefulWidget {
  const LeaveTab({super.key});

  @override
  State<LeaveTab> createState() => _LeaveTabState();
}

class _LeaveTabState extends State<LeaveTab> {
  final LeaveService leaveService = LeaveService();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  String leaveType = 'Cuti';
  DateTime? startDate;
  DateTime? endDate;
  final TextEditingController reasonController = TextEditingController();

  bool isLoading = true;
  bool isSubmitting = false;

  Map<String, dynamic>? myProfile;
  List<Map<String, dynamic>> myRequests = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    reasonController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      setState(() {
        isLoading = true;
      });

      final profile = await leaveService.getMyProfile();
      final requests = await leaveService.getMyLeaveRequests();

      if (!mounted) return;

      setState(() {
        myProfile = profile;
        myRequests = requests;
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

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')} '
        '${AppUtils.monthName(date.month)} '
        '${date.year}';
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: startDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked != null) {
      setState(() {
        startDate = picked;
        if (endDate != null && endDate!.isBefore(startDate!)) {
          endDate = startDate;
        }
      });
    }
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: endDate ?? startDate ?? DateTime.now(),
      firstDate: startDate ?? DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked != null) {
      setState(() {
        endDate = picked;
      });
    }
  }

  Future<void> _submitLeave() async {
    if (!_formKey.currentState!.validate()) return;

    if (startDate == null || endDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tanggal mulai dan selesai harus diisi'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final daysCount = leaveService.calculateDaysCount(startDate!, endDate!);

    if (daysCount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rentang tanggal tidak valid'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      setState(() {
        isSubmitting = true;
      });

      await leaveService.submitLeaveRequest(
        leaveType: leaveType,
        startDate: startDate!,
        endDate: endDate!,
        reason: reasonController.text.trim(),
        daysCount: daysCount,
      );

      if (!mounted) return;

      reasonController.clear();
      setState(() {
        leaveType = 'Cuti';
        startDate = null;
        endDate = null;
        isSubmitting = false;
      });

      await _loadData();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pengajuan cuti berhasil dikirim'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSubmitting = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ErrorHandler.getMessage(e)),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _formatStatus(String? status) {
    switch (status) {
      case 'pending':
        return 'Menunggu approval';
      case 'approved':
        return 'Disetujui';
      case 'rejected':
        return 'Ditolak';
      default:
        return 'Unknown';
    }
  }

  Color _statusColor(String? status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final leaveBalance = myProfile?['leave_balance'] ?? 12;
    final contractStart = myProfile?['contract_start'];
    final contractEnd = myProfile?['contract_end'];
    final fullName = myProfile?['full_name'] ?? 'Karyawan';
    final department = myProfile?['department'] ?? '-';
    final position = myProfile?['position'] ?? '-';

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Cuti / Izin / Sakit',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            child: isLoading
                ? const Padding(
                    padding: EdgeInsets.only(top: 80),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF7C3AED), Color(0xFF9333EA)],
                          ),
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Icon(
                                Icons.event_note_rounded,
                                color: Colors.white,
                                size: 34,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    fullName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '$department • $position',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                    ),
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
                            child: _infoCard(
                              title: 'Sisa Cuti',
                              value: '$leaveBalance Hari',
                              icon: Icons.beach_access_rounded,
                              color: Colors.teal,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _infoCard(
                              title: 'Kontrak',
                              value: contractEnd == null
                                  ? 'Belum ada'
                                  : 'Sampai ${contractEnd.toString().split('T').first}',
                              icon: Icons.date_range_rounded,
                              color: Colors.indigo,
                            ),
                          ),
                        ],
                      ),

                      if (contractStart != null || contractEnd != null) ...[
                        const SizedBox(height: 14),
                        _infoCard(
                          title: 'Periode Kontrak',
                          value:
                              '${contractStart?.toString().split('T').first ?? '-'} s/d ${contractEnd?.toString().split('T').first ?? '-'}',
                          icon: Icons.work_history_rounded,
                          color: Colors.purple,
                          fullWidth: true,
                        ),
                      ],

                      const SizedBox(height: 22),
                      const Text(
                        'Form Pengajuan',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),

                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DropdownButtonFormField<String>(
                                value: leaveType,
                                decoration: const InputDecoration(
                                  labelText: 'Jenis Pengajuan',
                                  border: OutlineInputBorder(),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'Cuti',
                                    child: Text('Cuti'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Izin',
                                    child: Text('Izin'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Sakit',
                                    child: Text('Sakit'),
                                  ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    setState(() {
                                      leaveType = value;
                                    });
                                  }
                                },
                              ),
                              const SizedBox(height: 16),

                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: _pickStartDate,
                                      icon: const Icon(
                                        Icons.calendar_month_rounded,
                                      ),
                                      label: Text(
                                        startDate == null
                                            ? 'Tanggal Mulai'
                                            : _formatDate(startDate!),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: _pickEndDate,
                                      icon: const Icon(
                                        Icons.calendar_month_rounded,
                                      ),
                                      label: Text(
                                        endDate == null
                                            ? 'Tanggal Selesai'
                                            : _formatDate(endDate!),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),

                              TextFormField(
                                controller: reasonController,
                                maxLines: 4,
                                decoration: const InputDecoration(
                                  labelText: 'Alasan',
                                  border: OutlineInputBorder(),
                                  alignLabelWithHint: true,
                                ),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return 'Alasan wajib diisi';
                                  }
                                  if (value.trim().length < 10) {
                                    return 'Alasan minimal 10 karakter';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 18),

                              SizedBox(
                                width: double.infinity,
                                height: 52,
                                child: ElevatedButton.icon(
                                  onPressed: isSubmitting ? null : _submitLeave,
                                  icon: isSubmitting
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.send_rounded),
                                  label: Text(
                                    isSubmitting
                                        ? 'Mengirim...'
                                        : 'Kirim Pengajuan',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 22),
                      const Text(
                        'Riwayat Pengajuan',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),

                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: myRequests.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  'Belum ada pengajuan cuti',
                                  textAlign: TextAlign.center,
                                ),
                              )
                            : Column(
                                children: myRequests.map((item) {
                                  final status = item['status'] as String?;
                                  return ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: _statusColor(
                                        status,
                                      ).withValues(alpha: 0.12),
                                      child: Icon(
                                        Icons.description_rounded,
                                        color: _statusColor(status),
                                        size: 20,
                                      ),
                                    ),
                                    title: Text(
                                      '${item['leave_type']} • ${item['days_count']} hari',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${item['start_date']} s/d ${item['end_date']}',
                                    ),
                                    trailing: Text(
                                      _formatStatus(status),
                                      style: TextStyle(
                                        color: _statusColor(status),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _infoCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    bool fullWidth = false,
  }) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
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
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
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
}
