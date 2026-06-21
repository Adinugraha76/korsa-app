import 'package:flutter/material.dart';

import 'attendance_tab.dart';
import 'employee_home_tab.dart';
import 'leave_tab.dart';
import 'payroll_tab.dart';
import 'profile_tab.dart';
import '../../../services/foreground_attendance_service.dart';

class EmployeeMainPage extends StatefulWidget {
  const EmployeeMainPage({super.key});

  @override
  State<EmployeeMainPage> createState() => _EmployeeMainPageState();
}

class _EmployeeMainPageState extends State<EmployeeMainPage> {
  int currentIndex = 0;

  late final List<Widget> pages;

  @override
  void initState() {
    super.initState();

    pages = [
      EmployeeHomeTab(
        onNavigateToTab: (index) {
          setState(() {
            currentIndex = index;
          });
        },
      ),
      const AttendanceTab(),
      const LeaveTab(),
      const PayrollTab(),
      const ProfileTab(),
    ];

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ForegroundAttendanceService.instance.start();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: currentIndex, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        type: BottomNavigationBarType.fixed,
        onTap: (index) {
          setState(() {
            currentIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.fingerprint_rounded),
            label: 'Absensi',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.event_note_rounded),
            label: 'Cuti',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.payments_rounded),
            label: 'Gaji',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
