import 'package:material_ui/material_ui.dart';
import 'admin_extra.dart';
import 'services/paise_wala_service.dart';

class AdminWithdrawalsTab extends StatefulWidget {
  const AdminWithdrawalsTab({super.key});

  @override
  State<AdminWithdrawalsTab> createState() => _AdminWithdrawalsTabState();
}

class _AdminWithdrawalsTabState extends State<AdminWithdrawalsTab> {
  final service = PaiseWalaService.instance;

  List<Map<String, dynamic>> requests = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadRequests();
  }

  Future<void> loadRequests() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final result = await service.getAdminWithdrawals();
      if (!mounted) return;
      setState(() {
        requests = result;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> processRequest(
    Map<String, dynamic> request,
    bool approve,
  ) async {
    final id = request['id']?.toString();
    if (id == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(approve ? 'Approve request?' : 'Reject request?'),
        content: Text(
          approve
              ? 'Approve this ${request['points']} points request?'
              : 'Reject this request? The points will be refunded automatically.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(approve ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await service.decideWithdrawal(
        requestId: id,
        approve: approve,
        note: approve ? 'Approved by admin' : 'Rejected by admin',
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(approve
              ? 'Request approved'
              : 'Request rejected and points refunded'),
        ),
      );
      await loadRequests();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Action failed: $e')),
      );
    }
  }

  Color statusColor(String status) {
    switch (status) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = requests
        .where((r) => r['status'] == 'pending')
        .length;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: loadRequests,
        child: ListView(
          padding: const EdgeInsets.all(17),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Admin Panel',
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF102B59),
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Manage withdrawal requests',
                        style: TextStyle(color: Color(0xFF687B96)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: loadRequests,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Card(
              color: const Color(0xFFE8F4FF),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    const Icon(
                      Icons.pending_actions,
                      size: 35,
                      color: Color(0xFF0879E8),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Pending requests'),
                        Text(
                          '$pending',
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF102B59),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'All withdrawal requests',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: Color(0xFF102B59),
              ),
            ),
            const SizedBox(height: 10),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(35),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.red),
                      const SizedBox(height: 8),
                      Text(error!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: loadRequests,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            else if (requests.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(22),
                  child: Center(
                    child: Text('No withdrawal requests yet.'),
                  ),
                ),
              )
            else
              ...requests.map((request) {
                final status =
                    request['status']?.toString() ?? 'pending';
                final userId =
                    request['user_id']?.toString() ?? 'Unknown';
                final requestId =
                    request['id']?.toString() ?? '';

                return Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.account_balance_wallet,
                              color: Color(0xFF0879E8),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${request['points']} Game Coins',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF102B59),
                                ),
                              ),
                            ),
                            Chip(
                              label: Text(status.toUpperCase()),
                              backgroundColor:
                                  statusColor(status).withValues(alpha: .12),
                              labelStyle: TextStyle(
                                color: statusColor(status),
                                fontWeight: FontWeight.w800,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          'User ID: $userId',
                          style: const TextStyle(fontSize: 11),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          request['method'] == 'play_gift_card'
                              ? 'GOOGLE PLAY GIFT CARD → ${request['gift_card_email']}  (₹${((request['points'] as num?) ?? 0) / 100})'
                              : 'UPI → ${request['upi_id'] ?? '-'}  (₹${((request['points'] as num?) ?? 0) / 100})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          'Request ID: $requestId',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.grey,
                          ),
                        ),
                        if (status == 'pending') ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () =>
                                      processRequest(request, false),
                                  child: const Text('Reject'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton(
                                  onPressed: () =>
                                      processRequest(request, true),
                                  child: const Text('Approve'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}


/// Admin area: withdrawals (existing) + new game-coin management tabs.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 4,
      child: SafeArea(
        child: Column(
          children: [
            TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: 'Withdrawals'),
                Tab(text: 'Game rewards'),
                Tab(text: 'Catalog'),
                Tab(text: 'History'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  AdminWithdrawalsTab(),
                  AdminSubmissionsTab(),
                  AdminCatalogTab(),
                  AdminHistoryTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
