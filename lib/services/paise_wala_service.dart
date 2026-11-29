import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';

class PaiseWalaService {
  PaiseWalaService._();

  static final instance = PaiseWalaService._();
  final SupabaseClient db = Supabase.instance.client;

  User? get currentUser => db.auth.currentUser;

  bool get isAdmin =>
      currentUser?.appMetadata['role'] == 'admin';

  String createRequestKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));

    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  Future<Map<String, dynamic>?> getProfile() async {
    final user = currentUser;
    if (user == null) throw Exception('Please login first');

    return await db.from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();
  }

  Future<Map<String, dynamic>?> getWallet() async {
    final user = currentUser;
    if (user == null) throw Exception('Please login first');

    return await db.from('wallets')
        .select()
        .eq('user_id', user.id)
        .maybeSingle();
  }

  Future<List<Map<String, dynamic>>> getTransactions() async {
    final user = currentUser;
    if (user == null) throw Exception('Please login first');

    final data = await db.from('wallet_transactions')
        .select()
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(50);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<List<Map<String, dynamic>>> getMyWithdrawals() async {
    final user = currentUser;
    if (user == null) throw Exception('Please login first');

    final data = await db.from('withdrawal_requests')
        .select()
        .eq('user_id', user.id)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<List<Map<String, dynamic>>> getActiveTasks() async {
    final data = await db.from('tasks')
        .select()
        .eq('is_active', true)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<String> requestWithdrawal(int points) async {
    if (currentUser == null) throw Exception('Please login first');
    if (points <= 0) throw Exception('Invalid points amount');

    final result = await db.rpc(
      'request_withdrawal',
      params: {
        'p_points': points,
        'p_idempotency_key': createRequestKey(),
      },
    );

    return result.toString();
  }

  Future<List<Map<String, dynamic>>> getAdminWithdrawals() async {
    if (!isAdmin) throw Exception('Admin access required');

    final data = await db.from('withdrawal_requests')
        .select()
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<void> decideWithdrawal({
    required String requestId,
    required bool approve,
    String? note,
  }) async {
    if (!isAdmin) throw Exception('Admin access required');

    await db.rpc(
      'admin_decide_withdrawal',
      params: {
        'p_request_id': requestId,
        'p_decision': approve ? 'approved' : 'rejected',
        'p_note': note,
      },
    );
  }

  Future<void> signOut() async {
    await db.auth.signOut();
  }
}
