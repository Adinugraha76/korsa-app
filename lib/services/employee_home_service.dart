import 'package:supabase_flutter/supabase_flutter.dart';

class EmployeeHomeService {
  final SupabaseClient supabase = Supabase.instance.client;

  Future<Map<String, dynamic>?> getMyProfile() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      throw Exception('User belum login');
    }

    final data = await supabase
        .from('profiles')
        .select(
          'id, full_name, role, department, position, leave_balance, '
          'contract_start, contract_end, phone_number, address, avatar_url',
        )
        .eq('id', user.id)
        .maybeSingle();

    return data;
  }
}
