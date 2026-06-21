import 'package:flutter/material.dart';
import '../../services/attendance_history_service.dart';
import '../../services/attendance_pdf_service.dart';
import '../../utils/app_utils.dart';

class AttendanceHistoryPage extends StatefulWidget {
  const AttendanceHistoryPage({super.key});

  @override
  State<AttendanceHistoryPage> createState() => _AttendanceHistoryPageState();
}

class _AttendanceHistoryPageState extends State<AttendanceHistoryPage> {
  final _service = AttendanceHistoryService();
  final _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _records = [];
  Map<String, int> _summary = {
    'hadir': 0,
    'terlambat': 0,
    'cuti': 0,
    'lembur': 0,
    'alpha': 0,
  };
  List<String> _departments = [];
  List<Map<String, dynamic>> _employees = [];

  bool _isLoading = false;
  String? _error;

  // Filters
  DateTime _startDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  DateTime _endDate = DateTime.now();
  String? _selectedDept;
  String? _selectedUserId;
  String? _selectedStatus;

  static const List<String> _statusOptions = [
    'Hadir',
    'Terlambat',
    'Cuti',
    'Izin',
    'Sakit',
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final depts = await _service.getDepartments();
    final emps = await _service.getAllEmployees();
    setState(() {
      _departments = depts;
      _employees = emps;
    });
    // Default: minggu ini
    _setThisWeek();
  }

  // ── Quick date filters ──────────────────────────────────────────────────────

  void _setToday() {
    final now = DateTime.now();
    setState(() {
      _startDate = DateTime(now.year, now.month, now.day);
      _endDate = now;
    });
    _loadData();
  }

  void _setThisWeek() {
    final now = DateTime.now();
    final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
    setState(() {
      _startDate = DateTime(
        startOfWeek.year,
        startOfWeek.month,
        startOfWeek.day,
      );
      _endDate = now;
    });
    _loadData();
  }

  void _setThisMonth() {
    final now = DateTime.now();
    setState(() {
      _startDate = DateTime(now.year, now.month, 1);
      _endDate = now;
    });
    _loadData();
  }

  Future<void> _pickCustomRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: Color(0xFF2563EB),
          ),
        ),
        child: child!,
      ),
    );
    if (range != null) {
      setState(() {
        _startDate = range.start;
        _endDate = range.end;
      });
      _loadData();
    }
  }

  // ── Load data ────────────────────────────────────────────────────────────────

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getHistory(
          startDate: _startDate,
          endDate: _endDate,
          department: _selectedDept,
          filterUserId: _selectedUserId,
          statusFilter: _selectedStatus,
          searchName: _searchCtrl.text.trim(),
        ),
        _service.getSummary(
          startDate: _startDate,
          endDate: _endDate,
          department: _selectedDept,
          filterUserId: _selectedUserId,
        ),
      ]);
      setState(() {
        _records = results[0] as List<Map<String, dynamic>>;
        _summary = results[1] as Map<String, int>;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Gagal memuat data. Silakan coba lagi.';
        _isLoading = false;
      });
    }
  }

  // ── PDF export ───────────────────────────────────────────────────────────────

  Future<void> _exportPdf() async {
    if (_records.isEmpty) {
      _showSnack('Tidak ada data untuk diekspor.');
      return;
    }
    try {
      final period =
          '${AppUtils.formatDate(_startDate.toIso8601String())} – '
          '${AppUtils.formatDate(_endDate.toIso8601String())}';
      await AttendancePdfService.instance.generateAndPrint(
        records: _records,
        summary: _summary,
        period: period,
      );
    } catch (_) {
      _showSnack('Gagal mengekspor PDF. Silakan coba lagi.');
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Riwayat Absensi',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Export PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFDC2626)),
            onPressed: _exportPdf,
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: RefreshIndicator(
            onRefresh: _loadData,
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      children: [
                        _buildQuickDateBar(),
                        const SizedBox(height: 10),
                        _buildFilterRow(),
                        const SizedBox(height: 10),
                        _buildSearchBar(),
                        const SizedBox(height: 14),
                        _buildSummaryCards(),
                        const SizedBox(height: 14),
                      ],
                    ),
                  ),
                ),
                _buildRecordList(),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Quick date bar ───────────────────────────────────────────────────────────

  Widget _buildQuickDateBar() {
    final periodText =
        '${AppUtils.formatDate(_startDate.toIso8601String())} – '
        '${AppUtils.formatDate(_endDate.toIso8601String())}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _quickBtn('Hari Ini', _setToday),
              const SizedBox(width: 8),
              _quickBtn('Minggu Ini', _setThisWeek),
              const SizedBox(width: 8),
              _quickBtn('Bulan Ini', _setThisMonth),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _pickCustomRange,
                icon: const Icon(Icons.date_range_rounded, size: 16),
                label: const Text('Custom'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF2563EB),
                  side: const BorderSide(color: Color(0xFF2563EB)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(Icons.calendar_today_rounded,
                size: 13, color: Color(0xFF64748B)),
            const SizedBox(width: 4),
            Text(
              periodText,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _quickBtn(String label, VoidCallback onTap) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        elevation: 0,
      ),
      child: Text(label, style: const TextStyle(fontSize: 13)),
    );
  }

  // ── Filter row ───────────────────────────────────────────────────────────────

  Widget _buildFilterRow() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          // Departemen
          _filterDropdown<String?>(
            hint: 'Semua Departemen',
            value: _selectedDept,
            items: [
              const DropdownMenuItem(value: null, child: Text('Semua Departemen')),
              ..._departments.map(
                (d) => DropdownMenuItem(value: d, child: Text(d)),
              ),
            ],
            onChanged: (v) {
              setState(() {
                _selectedDept = v;
                _selectedUserId = null;
              });
              _loadData();
            },
          ),
          const SizedBox(width: 8),
          // Karyawan
          _filterDropdown<String?>(
            hint: 'Semua Karyawan',
            value: _selectedUserId,
            items: [
              const DropdownMenuItem(
                value: null,
                child: Text('Semua Karyawan'),
              ),
              ..._employees
                  .where(
                    (e) =>
                        _selectedDept == null ||
                        e['department'] == _selectedDept,
                  )
                  .map(
                    (e) => DropdownMenuItem(
                      value: e['id'] as String,
                      child: Text(e['full_name'] as String? ?? '-'),
                    ),
                  ),
            ],
            onChanged: (v) {
              setState(() => _selectedUserId = v);
              _loadData();
            },
          ),
          const SizedBox(width: 8),
          // Status
          _filterDropdown<String?>(
            hint: 'Semua Status',
            value: _selectedStatus,
            items: [
              const DropdownMenuItem(
                value: null,
                child: Text('Semua Status'),
              ),
              ..._statusOptions.map(
                (s) => DropdownMenuItem(value: s, child: Text(s)),
              ),
            ],
            onChanged: (v) {
              setState(() => _selectedStatus = v);
              _loadData();
            },
          ),
        ],
      ),
    );
  }

  Widget _filterDropdown<T>({
    required String hint,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          hint: Text(
            hint,
            style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
          ),
          items: items,
          onChanged: onChanged,
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF1E293B),
          ),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: Color(0xFF64748B),
          ),
        ),
      ),
    );
  }

  // ── Search bar ───────────────────────────────────────────────────────────────

  Widget _buildSearchBar() {
    return TextField(
      controller: _searchCtrl,
      onChanged: (_) => _loadData(),
      decoration: InputDecoration(
        hintText: 'Cari nama karyawan...',
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: Color(0xFF94A3B8),
        ),
        suffixIcon: _searchCtrl.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear_rounded, color: Color(0xFF94A3B8)),
                onPressed: () {
                  _searchCtrl.clear();
                  _loadData();
                },
              )
            : null,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
        ),
      ),
    );
  }

  // ── Summary cards ────────────────────────────────────────────────────────────

  Widget _buildSummaryCards() {
    final items = [
      (
        'Total Hadir',
        _summary['hadir'] ?? 0,
        Icons.check_circle_rounded,
        const Color(0xFF16A34A),
      ),
      (
        'Terlambat',
        _summary['terlambat'] ?? 0,
        Icons.schedule_rounded,
        const Color(0xFFF59E0B),
      ),
      (
        'Cuti / Izin',
        _summary['cuti'] ?? 0,
        Icons.beach_access_rounded,
        const Color(0xFF2563EB),
      ),
      (
        'Lembur',
        _summary['lembur'] ?? 0,
        Icons.more_time_rounded,
        const Color(0xFF7C3AED),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardW = constraints.maxWidth > 600
            ? (constraints.maxWidth - 12 * 3) / 4
            : (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: items.map((item) {
            return SizedBox(
              width: cardW,
              child: _SummaryCard(
                label: item.$1,
                value: item.$2,
                icon: item.$3,
                color: item.$4,
              ),
            );
          }).toList(),
        );
      },
    );
  }

  // ── Record list ──────────────────────────────────────────────────────────────

  Widget _buildRecordList() {
    if (_isLoading) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_error != null) {
      return SliverToBoxAdapter(
        child: _EmptyState(
          icon: Icons.error_outline_rounded,
          message: _error!,
          color: const Color(0xFFDC2626),
        ),
      );
    }

    if (_records.isEmpty) {
      return SliverToBoxAdapter(
        child: _EmptyState(
          icon: Icons.inbox_rounded,
          message: 'Tidak ada data absensi\npada periode ini.',
          color: const Color(0xFF94A3B8),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _AttendanceCard(record: _records[index]),
            );
          },
          childCount: _records.length,
        ),
      ),
    );
  }
}

// ── Widget: Summary Card ──────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final Color color;

  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value.toString(),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Widget: Attendance Record Card ────────────────────────────────────────────

class _AttendanceCard extends StatelessWidget {
  final Map<String, dynamic> record;

  const _AttendanceCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final status = record['status_kehadiran'] as String? ?? '-';
    final isLate = record['is_late'] as bool? ?? false;
    final lateMin = record['late_minutes'] as int? ?? 0;
    final overtimeMin = record['overtime_minutes'] as int? ?? 0;
    final workPoints = record['work_points'] as int? ?? 0;
    final isLeave = record['record_type'] == 'leave';
    final leavePeriod = record['leave_period'] as String?;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: nama + status badge
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: _statusColor(status).withValues(alpha: 0.12),
                  child: Text(
                    _initials(record['full_name'] as String? ?? '-'),
                    style: TextStyle(
                      color: _statusColor(status),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record['full_name'] as String? ?? '-',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        '${record['department'] ?? '-'} · ${record['position'] ?? '-'}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusBadge(status: status),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),

            // Detail info
            if (isLeave) ...[
              _infoRow(Icons.calendar_today_rounded, 'Tanggal',
                  AppUtils.formatDate(record['attendance_date'])),
              if (leavePeriod != null)
                _infoRow(Icons.date_range_rounded, 'Periode', leavePeriod),
            ] else ...[
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  _infoChip(
                    Icons.calendar_today_rounded,
                    AppUtils.formatDate(record['attendance_date']),
                  ),
                  _infoChip(
                    Icons.login_rounded,
                    _fmtTime(record['check_in_time']),
                    label: 'Masuk',
                  ),
                  _infoChip(
                    Icons.logout_rounded,
                    _fmtTime(record['check_out_time']),
                    label: 'Pulang',
                  ),
                  if (isLate)
                    _infoChip(
                      Icons.schedule_rounded,
                      '$lateMin menit',
                      label: 'Terlambat',
                      color: const Color(0xFFF59E0B),
                    ),
                  if (overtimeMin > 0)
                    _infoChip(
                      Icons.more_time_rounded,
                      '$overtimeMin menit',
                      label: 'Lembur',
                      color: const Color(0xFF7C3AED),
                    ),
                  if (workPoints > 0)
                    _infoChip(
                      Icons.star_rounded,
                      '$workPoints poin',
                      label: 'Poin',
                      color: const Color(0xFF2563EB),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: const Color(0xFF94A3B8)),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(
    IconData icon,
    String value, {
    String? label,
    Color color = const Color(0xFF475569),
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          if (label != null) ...[
            Text(
              '$label: ',
              style: TextStyle(fontSize: 11, color: color.withValues(alpha: 0.7)),
            ),
          ],
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Hadir':
        return const Color(0xFF16A34A);
      case 'Terlambat':
        return const Color(0xFFF59E0B);
      case 'Cuti':
      case 'Izin':
        return const Color(0xFF2563EB);
      case 'Sakit':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF94A3B8);
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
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

// ── Widget: Status Badge ──────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    switch (status) {
      case 'Hadir':
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF16A34A);
        break;
      case 'Terlambat':
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFFB45309);
        break;
      case 'Cuti':
      case 'Izin':
        bg = const Color(0xFFDBEAFE);
        fg = const Color(0xFF1D4ED8);
        break;
      case 'Sakit':
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFFDC2626);
        break;
      default:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

// ── Widget: Empty State ───────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final Color color;

  const _EmptyState({
    required this.icon,
    required this.message,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: [
          Icon(icon, size: 56, color: color.withValues(alpha: 0.4)),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: color.withValues(alpha: 0.7),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
