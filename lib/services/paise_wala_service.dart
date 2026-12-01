import 'dart:math';
import 'package:android_id/android_id.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns Supabase/Dart errors into short, readable messages.
String friendlyError(Object e) {
  if (e is PostgrestException) return e.message;
  return e.toString().replaceFirst('Exception: ', '');
}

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

  // ---------- helpers ----------
  Map<String, dynamic> _asMap(dynamic v) =>
      Map<String, dynamic>.from((v ?? <String, dynamic>{}) as Map);

  List<Map<String, dynamic>> _asList(dynamic v) => ((v ?? <dynamic>[]) as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  // ---------- Unlock Coins ----------
  Future<List<Map<String, dynamic>>> getUnlockTransactions() async {
    final user = currentUser;
    if (user == null) throw Exception('Please login first');
    final data = await db
        .from('unlock_coin_transactions')
        .select()
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(data);
  }

  // ---------- Daily bonus ----------
  Future<Map<String, dynamic>> getDailyBonusStatus() async =>
      _asMap(await db.rpc('get_daily_bonus_status'));

  Future<Map<String, dynamic>> claimDailyBonus() async =>
      _asMap(await db.rpc('claim_daily_bonus'));

  // ---------- Catalog ----------
  Future<List<Map<String, dynamic>>> getCatalog({String? search}) async =>
      _asList(await db.rpc('get_catalog', params: {
        'p_search': (search == null || search.trim().isEmpty) ? null : search.trim(),
        'p_category': null,
        'p_limit': 200,
        'p_offset': 0,
      }));

  Future<Map<String, dynamic>> unlockGame(String gameId) async =>
      _asMap(await db.rpc('unlock_game', params: {'p_game_id': gameId}));

  // ---------- Tasks / provider activities ----------
  Future<void> submitActivity(String taskId, String proof) async {
    if (currentUser == null) throw Exception('Please login first');
    await db.rpc('submit_activity',
        params: {'p_task_id': taskId, 'p_proof': proof});
  }

  // ---------- Withdrawal (UPI) ----------
  Future<String> requestWithdrawalUpi(int points, String upiId) async {
    if (currentUser == null) throw Exception('Please login first');
    final result = await db.rpc('request_withdrawal_upi', params: {
      'p_points': points,
      'p_upi_id': upiId,
      'p_idempotency_key': createRequestKey(),
    });
    return result.toString();
  }

  // ---------- Device lock ----------
  Future<void> bindDevice() async {
    final id = await const AndroidId().getId();
    if (id == null || id.isEmpty) {
      throw Exception('Could not read device identifier');
    }
    await db.rpc('bind_device', params: {'p_device_id': id});
  }

  // ---------- Referrals ----------
  Future<Map<String, dynamic>> getReferralStats() async =>
      _asMap(await db.rpc('get_referral_stats'));

  Future<void> applyReferralCode(String code) async {
    await db.rpc('apply_referral_code', params: {'p_code': code});
  }

  // ---------- Redemption (UPI / Google Play gift card) ----------
  Future<String> requestRedemption({
    required int amountRupees,
    required String method,
    required String destination,
  }) async {
    if (currentUser == null) throw Exception('Please login first');
    final result = await db.rpc('request_redemption', params: {
      'p_amount_rupees': amountRupees,
      'p_method': method,
      'p_destination': destination,
      'p_idempotency_key': createRequestKey(),
    });
    return result.toString();
  }

  // ---------- Account ----------
  Future<void> deleteMyAccount() async {
    await db.rpc('delete_my_account');
  }

  // ---------- Admin ----------
  void _requireAdmin() {
    if (!isAdmin) throw Exception('Admin access required');
  }

  Future<List<Map<String, dynamic>>> adminListSubmissions(
      {String? status = 'pending'}) async {
    _requireAdmin();
    return _asList(
        await db.rpc('admin_list_game_submissions', params: {'p_status': status}));
  }

  Future<void> adminReviewSubmission({
    required String submissionId,
    required bool approve,
    String? note,
  }) async {
    _requireAdmin();
    await db.rpc('admin_review_activity_submission', params: {
      'p_submission_id': submissionId,
      'p_decision': approve ? 'approved' : 'rejected',
      'p_note': note,
    });
  }

  Future<List<Map<String, dynamic>>> adminListGames() async {
    _requireAdmin();
    return _asList(await db.rpc('admin_list_games'));
  }

  Future<void> adminUpsertGame({
    String? id,
    required String title,
    String? description,
    String? iconUrl,
    String? category,
    String? downloadUrl,
    String? providerRef,
    bool isActive = true,
    bool isFree = false,
    int sortOrder = 0,
  }) async {
    _requireAdmin();
    String? n(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    await db.rpc('admin_upsert_game', params: {
      'p_id': id,
      'p_title': title,
      'p_description': n(description),
      'p_icon_url': n(iconUrl),
      'p_category': n(category),
      'p_download_url': n(downloadUrl),
      'p_provider_ref': n(providerRef),
      'p_is_active': isActive,
      'p_is_free': isFree,
      'p_sort_order': sortOrder,
    });
  }

  Future<List<Map<String, dynamic>>> adminListCoinTransactions() async {
    _requireAdmin();
    return _asList(
        await db.rpc('admin_list_coin_transactions', params: {'p_limit': 200}));
  }

  Future<List<Map<String, dynamic>>> adminListDailyClaims() async {
    _requireAdmin();
    return _asList(
        await db.rpc('admin_list_daily_claims', params: {'p_limit': 200}));
  }

  Future<List<Map<String, dynamic>>> adminListAdVerifications() async {
    _requireAdmin();
    return _asList(
        await db.rpc('admin_list_ad_verifications', params: {'p_limit': 200}));
  }

  Future<void> signOut() async {
    await db.auth.signOut();
  }
}
