import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/attendance_history_service.dart';
import '../../services/auth_service.dart';
import '../../utils/app_utils.dart';
import '../../widgets/dashboard_menu_card.dart';
import '../../widgets/dashboard_stat_card.dart';
import '../auth/login_page.dart';
import '../notification_center_page.dart';
import 'attendance_history_page.dart';
import 'employee_management_page.dart';
import 'leave_approval_page.dart';
import 'office_location_page.dart';
import 'payroll_report_page.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final _supabase = Supabase.instance.client;
  final _historyService = AttendanceHistoryService();

  // ── Stat cards ──────────────────────────────────────────────────────────────
  int _totalEmployees = 0;
  int _hadirToday = 0;
  int _terlambatToday = 0;
  int _belumAbsen = 0;
  int _sedangCuti = 0;
  int _lemburTodayMin = 0;
  int _pendingApprovals = 0;
  double _payrollThisMonth = 0;

  // ── Chart: pie (hari ini) ───────────────────────────────────────────────────
  int _pieHadir = 0;
  int _pieTerlambat = 0;
  int _pieCuti = 0;
  int _pieAlpha = 0;

  // ── Chart: bar (6 bulan) ───────────────────────────────────────────────────
  List<Map<String, dynamic>> _monthlyTrend = [];

  // ── Insights ────────────────────────────────────────────────────────────────
  String _bestDept = '-';
  String _worstDept = '-';

  // ── Notifikasi badge ────────────────────────────────────────────────────────
  int _unreadCount = 0;

  bool _isLoading = true;

  // Pie chart: hover index
  int _pieTouchedIndex = -1;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    try {
      await Future.wait([
        _loadStats(),
        _loadChartData(),
        _loadInsights(),
        _loadUnreadCount(),
      ]);
    } catch (e) {
      debugPrint('Dashboard error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Stats ───────────────────────────────────────────────────────────────────

  Future<void> _loadStats() async {
    final today = DateTime.now();
    final todayStr = _ds(today);

    final results = await Future.wait([
      _supabase.from('profiles').select('id').eq('role', 'employee'),
      _supabase
          .from('attendance_logs')
          .select('id, is_late, overtime_minutes')
          .eq('attendance_date', todayStr),
      _supabase
          .from('leave_requests')
          .select('id')
          .eq('status', 'pending'),
      _supabase
          .from('payrolls')
          .select('company_total_cost')
          .eq('month', today.month)
          .eq('year', today.year),
      _supabase
          .from('leave_requests')
          .select('id')
          .eq('status', 'approved')
          .lte('start_date', todayStr)
          .gte('end_date', todayStr),
    ]);

    final employees = results[0] as List;
    final todayLogs = results[1] as List;
    final pending = results[2] as List;
    final payroll = results[3] as List;
    final cuti = results[4] as List;

    final hadir = todayLogs.length;
    final terlambat =
        todayLogs.where((l) => l['is_late'] == true).length;
    final lemburMin = todayLogs.fold<int>(
      0,
      (sum, l) => sum + ((l['overtime_minutes'] as int?) ?? 0),
    );
    double totalPayroll = 0;
    for (final p in payroll) {
      totalPayroll += (p['company_total_cost'] as num? ?? 0).toDouble();
    }

    setState(() {
      _totalEmployees = employees.length;
      _hadirToday = hadir;
      _terlambatToday = terlambat;
      _sedangCuti = cuti.length;
      _lemburTodayMin = lemburMin;
      _belumAbsen =
          (_totalEmployees - hadir - cuti.length).clamp(0, _totalEmployees);
      _pendingApprovals = pending.length;
      _payrollThisMonth = totalPayroll;
    });
  }

  // ── Chart data ───────────────────────────────────────────────────────────────

  Future<void> _loadChartData() async {
    // Pie: gunakan data hari ini dari _loadStats (shared via state)
    final today = DateTime.now();
    final todayStr = _ds(today);

    final todayLogs = await _supabase
        .from('attendance_logs')
        .select('is_late')
        .eq('attendance_date', todayStr);

    final cutiToday = await _supabase
        .from('leave_requests')
        .select('id')
        .eq('status', 'approved')
        .lte('start_date', todayStr)
        .gte('end_date', todayStr);

    final total = _totalEmployees > 0 ? _totalEmployees : 1;
    final hadir = (todayLogs as List).where((l) => l['is_late'] == false).length;
    final terlambat = (todayLogs).where((l) => l['is_late'] == true).length;
    final cuti = (cutiToday as List).length;
    final alpha = (total - hadir - terlambat - cuti).clamp(0, total);

    // Bar: 6 bulan terakhir
    final trend = await _historyService.getMonthlyTrend();

    setState(() {
      _pieHadir = hadir;
      _pieTerlambat = terlambat;
      _pieCuti = cuti;
      _pieAlpha = alpha;
      _monthlyTrend = trend;
    });
  }

  // ── Insights ─────────────────────────────────────────────────────────────────

  Future<void> _loadInsights() async {
    final insights = await _historyService.getDepartmentInsights();
    setState(() {
      _bestDept = insights['bestDept'] as String? ?? '-';
      _worstDept = insights['worstDept'] as String? ?? '-';
    });
  }

  // ── Unread count ─────────────────────────────────────────────────────────────

  Future<void> _loadUnreadCount() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;
      final data = await _supabase
          .from('notifications')
          .select('id')
          .eq('user_id', user.id)
          .eq('is_read', false);
      if (mounted) setState(() => _unreadCount = (data as List).length);
    } catch (_) {}
  }

  String _ds(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final greeting = '${AppUtils.greeting()}, selamat datang.';
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Dashboard HRD',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          Stack(
            children: [
              IconButton(
                tooltip: 'Notifikasi',
                icon: const Icon(Icons.notifications_rounded),
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationCenterPage(),
                    ),
                  );
                  _loadUnreadCount();
                },
              ),
              if (_unreadCount > 0)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: const BoxDecoration(
                      color: Color(0xFFDC2626),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        _unreadCount > 9 ? '9+' : _unreadCount.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              await AuthService().logout();
              if (!context.mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage()),
                (_) => false,
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: RefreshIndicator(
                  onRefresh: _loadAll,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildWelcomeCard(),
                        const SizedBox(height: 14),
                        Text(
                          greeting,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Ringkasan Hari Ini',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildStatGrid(),
                        const SizedBox(height: 20),
                        _buildSectionTitle('Distribusi Kehadiran Hari Ini'),
                        const SizedBox(height: 12),
                        _buildPieChart(),
                        const SizedBox(height: 20),
                        _buildSectionTitle('Tren Kehadiran 6 Bulan Terakhir'),
                        const SizedBox(height: 12),
                        _buildBarChart(),
                        const SizedBox(height: 20),
                        _buildSectionTitle('Insight Departemen'),
                        const SizedBox(height: 12),
                        _buildInsights(),
                        const SizedBox(height: 20),
                        _buildSectionTitle('Panel Manajemen'),
                        const SizedBox(height: 12),
                        _buildMenuCards(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  // ── Welcome card ─────────────────────────────────────────────────────────────

  Widget _buildWelcomeCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF111827), Color(0xFF334155)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.apartment_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Selamat Datang, HRD',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Kelola karyawan, absensi, cuti, dan payroll secara terpusat.',
                  style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Section title ─────────────────────────────────────────────────────────────

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: Color(0xFF1E293B),
      ),
    );
  }

  // ── Stat grid (6 cards) ───────────────────────────────────────────────────────

  Widget _buildStatGrid() {
    final stats = [
      (
        'Total Karyawan',
        _totalEmployees.toString(),
        Icons.groups_rounded,
        const Color(0xFF4F46E5),
      ),
      (
        'Hadir Hari Ini',
        _hadirToday.toString(),
        Icons.verified_rounded,
        const Color(0xFF16A34A),
      ),
      (
        'Belum Absen',
        _belumAbsen.toString(),
        Icons.person_off_rounded,
        const Color(0xFFDC2626),
      ),
      (
        'Terlambat Hari Ini',
        _terlambatToday.toString(),
        Icons.schedule_rounded,
        const Color(0xFFF59E0B),
      ),
      (
        'Sedang Cuti',
        _sedangCuti.toString(),
        Icons.beach_access_rounded,
        const Color(0xFF0EA5E9),
      ),
      (
        'Lembur Hari Ini',
        '${_lemburTodayMin}m',
        Icons.more_time_rounded,
        const Color(0xFF7C3AED),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 700 ? 3 : 2;
        final cardW = (constraints.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: stats.map((s) {
            return SizedBox(
              width: cardW,
              child: DashboardStatCard(
                label: s.$1,
                value: s.$2,
                icon: s.$3,
                accentColor: s.$4,
              ),
            );
          }).toList(),
        );
      },
    );
  }

  // ── Pie chart ─────────────────────────────────────────────────────────────────

  Widget _buildPieChart() {
    final total = _pieHadir + _pieTerlambat + _pieCuti + _pieAlpha;

    if (total == 0) {
      return _chartEmpty('Belum ada data kehadiran hari ini.');
    }

    final sections = [
      (
        'Hadir',
        _pieHadir,
        const Color(0xFF16A34A),
      ),
      (
        'Terlambat',
        _pieTerlambat,
        const Color(0xFFF59E0B),
      ),
      (
        'Cuti',
        _pieCuti,
        const Color(0xFF2563EB),
      ),
      (
        'Belum',
        _pieAlpha,
        const Color(0xFFDC2626),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecor(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 500;
          return isWide
              ? Row(
                  children: [
                    SizedBox(
                      height: 180,
                      width: 180,
                      child: _pie(sections),
                    ),
                    const SizedBox(width: 24),
                    Expanded(child: _pieLegend(sections, total)),
                  ],
                )
              : Column(
                  children: [
                    SizedBox(
                      height: 180,
                      child: _pie(sections),
                    ),
                    const SizedBox(height: 16),
                    _pieLegend(sections, total),
                  ],
                );
        },
      ),
    );
  }

  Widget _pie(List<(String, int, Color)> sections) {
    return PieChart(
      PieChartData(
        pieTouchData: PieTouchData(
          touchCallback: (event, response) {
            setState(() {
              _pieTouchedIndex =
                  response?.touchedSection?.touchedSectionIndex ?? -1;
            });
          },
        ),
        sections: sections.asMap().entries.map((e) {
          final i = e.key;
          final s = e.value;
          final isTouched = i == _pieTouchedIndex;
          final pct = s.$2 / sections.fold<int>(0, (a, b) => a + b.$2);
          return PieChartSectionData(
            value: s.$2.toDouble(),
            color: s.$3,
            radius: isTouched ? 72 : 62,
            title: isTouched
                ? '${(pct * 100).toStringAsFixed(0)}%'
                : '',
            titleStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          );
        }).toList(),
        centerSpaceRadius: 28,
        sectionsSpace: 2,
      ),
    );
  }

  Widget _pieLegend(List<(String, int, Color)> sections, int total) {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: sections.map((s) {
        final pct = total > 0 ? (s.$2 / total * 100).toStringAsFixed(0) : '0';
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: s.$3,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${s.$1}: ${s.$2} ($pct%)',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF475569),
              ),
            ),
          ],
        );
      }).toList(),
    );
  }

  // ── Bar chart ─────────────────────────────────────────────────────────────────

  Widget _buildBarChart() {
    if (_monthlyTrend.isEmpty) {
      return _chartEmpty('Data bulanan belum tersedia.');
    }

    final maxY = _monthlyTrend.fold<int>(
      1,
      (prev, m) {
        final max = [
          (m['hadir'] as int? ?? 0),
          (m['terlambat'] as int? ?? 0),
          (m['cuti'] as int? ?? 0),
        ].reduce((a, b) => a > b ? a : b);
        return max > prev ? max : prev;
      },
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 16, 8),
      decoration: _cardDecor(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _barLegend(),
          const SizedBox(height: 12),
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                maxY: (maxY * 1.3).ceilToDouble(),
                alignment: BarChartAlignment.spaceAround,
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, gi, rod, ri) {
                      final labels = ['Hadir', 'Terlambat', 'Cuti'];
                      return BarTooltipItem(
                        '${labels[ri]}: ${rod.toY.toInt()}',
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= _monthlyTrend.length) {
                          return const SizedBox.shrink();
                        }
                        final m = _monthlyTrend[i];
                        return Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            AppUtils.monthName(m['month'] as int).substring(0, 3),
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (value, meta) {
                        if (value == 0 ||
                            value == meta.max ||
                            value != value.roundToDouble()) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          value.toInt().toString(),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF94A3B8),
                          ),
                        );
                      },
                    ),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: const Color(0xFFE2E8F0),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: _monthlyTrend.asMap().entries.map((e) {
                  final i = e.key;
                  final m = e.value;
                  return BarChartGroupData(
                    x: i,
                    barsSpace: 3,
                    barRods: [
                      BarChartRodData(
                        toY: (m['hadir'] as int? ?? 0).toDouble(),
                        color: const Color(0xFF16A34A),
                        width: 8,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      BarChartRodData(
                        toY: (m['terlambat'] as int? ?? 0).toDouble(),
                        color: const Color(0xFFF59E0B),
                        width: 8,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      BarChartRodData(
                        toY: (m['cuti'] as int? ?? 0).toDouble(),
                        color: const Color(0xFF2563EB),
                        width: 8,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _barLegend() {
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        _legendDot('Hadir', const Color(0xFF16A34A)),
        _legendDot('Terlambat', const Color(0xFFF59E0B)),
        _legendDot('Cuti', const Color(0xFF2563EB)),
      ],
    );
  }

  Widget _legendDot(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
      ],
    );
  }

  // ── Insights ──────────────────────────────────────────────────────────────────

  Widget _buildInsights() {
    return Column(
      children: [
        _insightCard(
          icon: Icons.emoji_events_rounded,
          color: const Color(0xFF16A34A),
          text: _bestDept == '-'
              ? 'Belum cukup data untuk menentukan departemen terbaik.'
              : 'Departemen $_bestDept memiliki tingkat kehadiran terbaik bulan ini.',
        ),
        const SizedBox(height: 8),
        _insightCard(
          icon: Icons.trending_up_rounded,
          color: const Color(0xFFF59E0B),
          text: _worstDept == '-' || _worstDept == _bestDept
              ? 'Keterlambatan masih dalam batas wajar bulan ini.'
              : 'Departemen $_worstDept memiliki tingkat keterlambatan tertinggi bulan ini.',
        ),
        const SizedBox(height: 8),
        _insightCard(
          icon: Icons.pending_actions_rounded,
          color: const Color(0xFF7C3AED),
          text: _pendingApprovals > 0
              ? 'Ada $_pendingApprovals pengajuan cuti menunggu persetujuan Anda.'
              : 'Tidak ada pengajuan cuti yang menunggu persetujuan.',
        ),
      ],
    );
  }

  Widget _insightCard({
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF334155),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Menu cards ─────────────────────────────────────────────────────────────

  Widget _buildMenuCards() {
    return Column(
      children: [
        DashboardMenuCard(
          icon: Icons.history_rounded,
          title: 'Riwayat Absensi',
          subtitle: 'Lihat dan filter semua data kehadiran karyawan',
          accentColor: const Color(0xFF0EA5E9),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AttendanceHistoryPage()),
          ),
        ),
        const SizedBox(height: 12),
        DashboardMenuCard(
          icon: Icons.people_alt_rounded,
          title: 'Manajemen Karyawan',
          subtitle: 'Tambah, lihat, dan kelola data karyawan',
          accentColor: const Color(0xFF4F46E5),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const EmployeeManagementPage()),
          ),
        ),
        const SizedBox(height: 12),
        DashboardMenuCard(
          icon: Icons.fact_check_rounded,
          title: 'Approval Cuti',
          subtitle: 'Setujui atau tolak pengajuan cuti karyawan',
          accentColor: const Color(0xFFF59E0B),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LeaveApprovalPage()),
          ),
        ),
        const SizedBox(height: 12),
        DashboardMenuCard(
          icon: Icons.payments_rounded,
          title: 'Payroll Report',
          subtitle: _payrollThisMonth > 0
              ? 'Bulan ini: ${AppUtils.formatCurrency(_payrollThisMonth)}'
              : 'Lihat laporan gaji dan biaya bulanan',
          accentColor: const Color(0xFF10B981),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PayrollReportPage()),
          ),
        ),
        const SizedBox(height: 12),
        DashboardMenuCard(
          icon: Icons.notifications_rounded,
          title: 'Pusat Notifikasi',
          subtitle: 'Lihat semua notifikasi dan pengajuan masuk',
          accentColor: const Color(0xFF7C3AED),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const NotificationCenterPage(),
              ),
            );
            _loadUnreadCount();
          },
        ),
        const SizedBox(height: 12),
        DashboardMenuCard(
          icon: Icons.location_on_rounded,
          title: 'Pengaturan Lokasi Kantor',
          subtitle: 'Atur koordinat dan radius geofence kantor',
          accentColor: const Color(0xFF0891B2),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const OfficeLocationPage()),
          ),
        ),
      ],
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  Widget _chartEmpty(String msg) {
    return Container(
      height: 100,
      alignment: Alignment.center,
      decoration: _cardDecor(),
      child: Text(
        msg,
        style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
      ),
    );
  }

  BoxDecoration _cardDecor() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }
}
