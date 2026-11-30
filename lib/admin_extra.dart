import 'package:material_ui/material_ui.dart';
import 'services/paise_wala_service.dart';

const Color _navy = Color(0xFF102B59);
const Color _muted = Color(0xFF687B96);

String _s(dynamic v) => v?.toString() ?? '-';

/// Generic refreshable list used by the admin tabs.
class _AdminAsyncList extends StatefulWidget {
  const _AdminAsyncList({
    super.key,
    required this.loader,
    required this.itemBuilder,
    required this.emptyText,
    this.header,
    this.fab,
  });

  final Future<List<Map<String, dynamic>>> Function() loader;
  final Widget Function(
      BuildContext context, Map<String, dynamic> item, Future<void> Function() reload)
      itemBuilder;
  final String emptyText;
  final Widget? header;
  final Widget Function(Future<void> Function() reload)? fab;

  @override
  State<_AdminAsyncList> createState() => _AdminAsyncListState();
}

class _AdminAsyncListState extends State<_AdminAsyncList> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await widget.loader();
      if (!mounted) return;
      setState(() {
        items = r;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = friendlyError(e);
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 80),
            children: [
              if (widget.header != null) widget.header!,
              if (loading)
                const Padding(
                    padding: EdgeInsets.all(30),
                    child: Center(child: CircularProgressIndicator()))
              else if (error != null)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(children: [
                          Text(error!, textAlign: TextAlign.center),
                          TextButton(onPressed: reload, child: const Text('Retry')),
                        ])))
              else if (items.isEmpty)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Center(child: Text(widget.emptyText))))
              else
                ...items.map((i) => widget.itemBuilder(context, i, reload)),
            ],
          ),
        ),
        if (widget.fab != null)
          Positioned(right: 16, bottom: 16, child: widget.fab!(reload)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Game reward submissions
// ---------------------------------------------------------------------------
class AdminSubmissionsTab extends StatelessWidget {
  const AdminSubmissionsTab({super.key});

  Future<void> _decide(BuildContext context, Map<String, dynamic> sub,
      bool approve, Future<void> Function() reload) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(approve ? 'Approve submission?' : 'Reject submission?'),
        content: Text(approve
            ? 'This credits ${sub['reward_points']} Game Coins to the user.'
            : 'No coins will be credited.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(approve ? 'Approve' : 'Reject')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await PaiseWalaService.instance.adminReviewSubmission(
        submissionId: sub['id'].toString(),
        approve: approve,
        note: approve ? 'Approved by admin' : 'Rejected by admin',
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(approve ? 'Approved' : 'Rejected')));
      await reload();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Action failed: ${friendlyError(e)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AdminAsyncList(
      loader: () => PaiseWalaService.instance.adminListSubmissions(status: null),
      emptyText: 'No game reward submissions.',
      itemBuilder: (context, sub, reload) {
        final status = _s(sub['status']);
        return Card(
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                      child: Text(_s(sub['task_title']),
                          style: const TextStyle(
                              color: _navy, fontWeight: FontWeight.w900))),
                  Chip(label: Text(status.toUpperCase())),
                ]),
                Text('Reward: ${_s(sub['reward_points'])} Game Coins',
                    style: const TextStyle(fontSize: 12)),
                SelectableText('User ID: ${_s(sub['user_id'])}',
                    style: const TextStyle(fontSize: 11)),
                SelectableText('Provider ref / proof: ${_s(sub['proof'])}',
                    style: const TextStyle(fontSize: 11, color: _muted)),
                Text('Submitted: ${_s(sub['created_at'])}',
                    style: const TextStyle(fontSize: 10, color: _muted)),
                if (status == 'pending') ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                        child: OutlinedButton(
                            onPressed: () => _decide(context, sub, false, reload),
                            child: const Text('Reject'))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: FilledButton(
                            onPressed: () => _decide(context, sub, true, reload),
                            child: const Text('Approve'))),
                  ]),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Catalog management
// ---------------------------------------------------------------------------
class AdminCatalogTab extends StatelessWidget {
  const AdminCatalogTab({super.key});

  Future<void> _edit(BuildContext context, Map<String, dynamic>? game,
      Future<void> Function() reload) async {
    final title = TextEditingController(text: game?['title']?.toString() ?? '');
    final desc = TextEditingController(text: game?['description']?.toString() ?? '');
    final icon = TextEditingController(text: game?['icon_url']?.toString() ?? '');
    final cat = TextEditingController(text: game?['category']?.toString() ?? '');
    final url = TextEditingController(text: game?['download_url']?.toString() ?? '');
    final prov = TextEditingController(text: game?['provider_ref']?.toString() ?? '');
    final sort = TextEditingController(text: _s(game?['sort_order'] ?? 0));
    var active = game?['is_active'] != false;
    var free = game?['is_free'] == true;

    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(game == null ? 'Add game / app' : 'Edit game / app'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Title *')),
              const SizedBox(height: 8),
              TextField(controller: desc, maxLines: 2, decoration: const InputDecoration(labelText: 'Description')),
              const SizedBox(height: 8),
              TextField(controller: icon, decoration: const InputDecoration(labelText: 'Icon / image URL')),
              const SizedBox(height: 8),
              TextField(controller: cat, decoration: const InputDecoration(labelText: 'Category')),
              const SizedBox(height: 8),
              TextField(controller: url, decoration: const InputDecoration(labelText: 'Download URL')),
              const SizedBox(height: 8),
              TextField(controller: prov, decoration: const InputDecoration(labelText: 'Provider reference')),
              const SizedBox(height: 8),
              TextField(controller: sort, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Sort order')),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active'),
                  value: active,
                  onChanged: (v) => setLocal(() => active = v)),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Free starter (unlocked for all)'),
                  value: free,
                  onChanged: (v) => setLocal(() => free = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );

    final values = (
      title.text, desc.text, icon.text, cat.text, url.text, prov.text,
      int.tryParse(sort.text.trim()) ?? 0,
    );
    for (final c in [title, desc, icon, cat, url, prov, sort]) {
      c.dispose();
    }
    if (save != true || !context.mounted) return;
    if (values.$1.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Title is required')));
      return;
    }
    try {
      await PaiseWalaService.instance.adminUpsertGame(
        id: game?['id']?.toString(),
        title: values.$1,
        description: values.$2,
        iconUrl: values.$3,
        category: values.$4,
        downloadUrl: values.$5,
        providerRef: values.$6,
        sortOrder: values.$7,
        isActive: active,
        isFree: free,
      );
      if (!context.mounted) return;
      await reload();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Save failed: ${friendlyError(e)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AdminAsyncList(
      loader: () => PaiseWalaService.instance.adminListGames(),
      emptyText: 'No games yet. Tap + to add real entries.',
      fab: (reload) => FloatingActionButton(
        onPressed: () => _edit(context, null, reload),
        child: const Icon(Icons.add),
      ),
      itemBuilder: (context, g, reload) {
        final active = g['is_active'] == true;
        return Card(
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(_s(g['title']),
                style: const TextStyle(color: _navy, fontWeight: FontWeight.w800)),
            subtitle: Text(
                '${_s(g['category'])} • ${active ? 'Active' : 'Inactive'}${g['is_free'] == true ? ' • Free starter' : ''}',
                style: const TextStyle(fontSize: 11)),
            trailing: IconButton(
                icon: const Icon(Icons.edit),
                onPressed: () => _edit(context, g, reload)),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// History: coin transactions / daily bonus / ad verifications
// ---------------------------------------------------------------------------
class AdminHistoryTab extends StatefulWidget {
  const AdminHistoryTab({super.key});

  @override
  State<AdminHistoryTab> createState() => _AdminHistoryTabState();
}

class _AdminHistoryTabState extends State<AdminHistoryTab> {
  int view = 0;
  static const labels = ['Coin transactions', 'Daily bonus', 'Ad rewards'];

  Future<List<Map<String, dynamic>>> _load() {
    final s = PaiseWalaService.instance;
    switch (view) {
      case 1:
        return s.adminListDailyClaims();
      case 2:
        return s.adminListAdVerifications();
      default:
        return s.adminListCoinTransactions();
    }
  }

  Widget _item(Map<String, dynamic> i) {
    String title;
    String sub;
    switch (view) {
      case 1:
        title = 'Day ${_s(i['streak_day'])}: +${_s(i['coins'])} Game Coins';
        sub = 'User ${_s(i['user_id'])}\n${_s(i['claim_date'])}';
        break;
      case 2:
        title = 'Ad reward ${_s(i['status'])}';
        sub = 'User ${_s(i['user_id'])}\nTx ${_s(i['transaction_id'])}\n${_s(i['created_at'])}';
        break;
      default:
        title = '${_s(i['wallet'])}: ${_s(i['tx_type'])} ${_s(i['coins'])}';
        sub = 'User ${_s(i['user_id'])}\n${_s(i['description'])}\n${_s(i['created_at'])}';
    }
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(title,
            style: const TextStyle(color: _navy, fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 10)),
        isThreeLine: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _AdminAsyncList(
      key: ValueKey<int>(view),
      loader: _load,
      emptyText: 'No records yet.',
      header: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Wrap(
          spacing: 8,
          children: List.generate(
              labels.length,
              (i) => ChoiceChip(
                  label: Text(labels[i]),
                  selected: view == i,
                  onSelected: (_) => setState(() => view = i))),
        ),
      ),
      itemBuilder: (context, item, reload) => _item(item),
    );
  }
}
