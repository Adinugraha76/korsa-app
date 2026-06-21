import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin/admin_dashboard.dart';
import '../employee/employee_dashboard.dart';
import 'login_page.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkSession());
  }

  Future<void> _checkSession() async {
    final supabase = Supabase.instance.client;
    final session = supabase.auth.currentSession;

    if (session == null || session.isExpired) {
      _goTo(const LoginPage());
      return;
    }

    try {
      final data = await supabase
          .from('profiles')
          .select('role')
          .eq('id', session.user.id)
          .maybeSingle();

      final role = data?['role'] as String?;

      if (!mounted) return;

      if (role == 'admin') {
        _goTo(const AdminDashboard());
      } else if (role == 'employee') {
        _goTo(const EmployeeDashboard());
      } else {
        _goTo(const LoginPage());
      }
    } catch (_) {
      if (!mounted) return;
      _goTo(const LoginPage());
    }
  }

  void _goTo(Widget page) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
