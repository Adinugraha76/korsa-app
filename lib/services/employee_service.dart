import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

class EmployeeService {
  final SupabaseClient supabase = Supabase.instance.client;

  String get _functionUrl {
    final base = dotenv.env['SUPABASE_URL'] ?? '';
    return '$base/functions/v1/create-employee';
  }

  Future<List<Map<String, dynamic>>> getAllEmployees() async {
    final data = await supabase
        .from('profiles')
        .select()
        .order('full_name', ascending: true);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<void> updateEmployeeProfile({
    required String employeeId,
    required int leaveBalance,
    DateTime? contractStart,
    DateTime? contractEnd,
  }) async {
    await supabase
        .from('profiles')
        .update({
          'leave_balance': leaveBalance,
          'contract_start': contractStart?.toIso8601String().split('T').first,
          'contract_end': contractEnd?.toIso8601String().split('T').first,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', employeeId);
  }

  Future<void> createEmployee({
    required String fullName,
    required String email,
    required String password,
    required String department,
    required String position,
  }) async {
    final session = supabase.auth.currentSession;
    final token = session?.accessToken ?? '';

    final response = await http.post(
      Uri.parse(_functionUrl),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'email': email,
        'password': password,
        'full_name': fullName,
        'role': 'employee',
        'department': department,
        'position': position,
      }),
    );

    if (response.statusCode != 200) {
      // Parse the body for known error signals; fallback to a generic message
      final body = response.body.toLowerCase();
      if (body.contains('email') && (body.contains('already') || body.contains('exist'))) {
        throw Exception('Email sudah digunakan oleh karyawan lain');
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw Exception('Tidak memiliki izin untuk menambahkan karyawan');
      }
      throw Exception('Gagal membuat akun karyawan (${response.statusCode})');
    }
  }
}
