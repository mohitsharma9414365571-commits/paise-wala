import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart' show pwBlue, pwNavy, pwMuted, pwGreen, pwPaleBlue;
import '../services/paise_wala_service.dart';
import 'activity_list_page.dart';
import 'watch_ad_page.dart';

class GamesPage extends StatefulWidget {
  const GamesPage({super.key});

  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> {
  final service = PaiseWalaService.instance;
  final searchController = TextEditingController();
  List<Map<String, dynamic>> games = [];
  int unlockCoins = 0;
  bool loading = true;
  String? error;
  String? busyGameId;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait([
        service.getCatalog(search: searchController.text),
        service.getWallet(),
      ]);
      if (!mounted) return;
      setState(() {
        games = results[0] as List<Map<String, dynamic>>;
        unlockCoins =
            ((results[1] as Map<String, dynamic>?)?['unlock_balance'] as num?)
                    ?.toInt() ??
                0;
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

  void toast(String m) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
  }

  Future<void> unlock(Map<String, dynamic> game) async {
    final id = game['id'].toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlock this game?'),
        content: Text(
            'Unlocking "${game['title']}" uses 1 Unlock Coin. You have $unlockCoins.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Unlock')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busyGameId = id);
    try {
      final r = await service.unlockGame(id);
      if (!mounted) return;
      toast(r['status'] == 'unlocked'
          ? 'Unlocked! 1 Unlock Coin used.'
          : 'Already unlocked. No coin used.');
    } catch (e) {
      if (!mounted) return;
      toast(friendlyError(e));
    }
    if (!mounted) return;
    setState(() => busyGameId = null);
    await load();
  }

  Future<void> open(Map<String, dynamic> game) async {
    final url = game['download_url']?.toString();
    if (url == null || url.isEmpty) {
      toast('Download link not added yet.');
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) {
      toast('Invalid link.');
      return;
    }
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) toast('Could not open the link.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Games')),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: pwPaleBlue,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.lock_open, color: pwBlue),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('Unlock Coins: $unlockCoins',
                          style: const TextStyle(
                              color: pwNavy, fontWeight: FontWeight.w800)),
                    ),
                    TextButton(
                      onPressed: () async {
                        await Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                                builder: (_) => const WatchAdPage()));
                        if (mounted) load();
                      },
                      child: const Text('Get coins'),
                    ),
                  ],
                ),
              ),
            ),
            Card(
              color: pwPaleBlue,
              child: const ListTile(
                leading: Icon(Icons.local_offer_outlined, color: pwBlue),
                title: Text('Offers & Surveys',
                    style: TextStyle(color: pwNavy, fontWeight: FontWeight.w800)),
                subtitle: Text(
                  'AYET placement is under review. Offers will appear here after approval and secure API setup.',
                  style: TextStyle(color: pwMuted, fontSize: 12),
                ),
                trailing: Chip(label: Text('Coming soon')),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => const ActivityListPage(
                          category: 'game', title: 'Game activities'))),
              icon: const Icon(Icons.emoji_events_outlined),
              label: const Text('Game activities (earn Game Coins)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => load(),
              decoration: InputDecoration(
                hintText: 'Search games & apps',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward), onPressed: load),
              ),
            ),
            const SizedBox(height: 12),
            if (loading)
              const Center(
                  child: Padding(
                      padding: EdgeInsets.all(30),
                      child: CircularProgressIndicator()))
            else if (error != null)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(children: [
                        Text(error!),
                        TextButton(onPressed: load, child: const Text('Retry')),
                      ])))
            else if (games.isEmpty)
              const Card(
                  child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('No games added yet.'))))
            else
              ...games.map(_gameCard),
          ],
        ),
      ),
    );
  }

  Widget _gameCard(Map<String, dynamic> g) {
    final unlocked = g['is_unlocked'] == true;
    final busy = busyGameId == g['id'].toString();
    final iconUrl = g['icon_url']?.toString();
    const fallback = CircleAvatar(
        backgroundColor: pwPaleBlue,
        child: Icon(Icons.sports_esports, color: pwBlue));
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: (iconUrl == null || iconUrl.isEmpty)
            ? fallback
            : ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(iconUrl,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stack) => fallback),
              ),
        title: Text(g['title']?.toString() ?? '',
            style: const TextStyle(
                color: pwNavy, fontWeight: FontWeight.w800, fontSize: 13)),
        subtitle: Text(
          '${g['category'] ?? ''}${(g['description'] ?? '').toString().isEmpty ? '' : '\n${g['description']}'}\n${unlocked ? 'Unlocked' : 'Locked • 1 Unlock Coin'}',
          style: TextStyle(
              color: unlocked ? pwGreen : pwMuted, fontSize: 11, height: 1.4),
        ),
        isThreeLine: true,
        trailing: unlocked
            ? FilledButton(onPressed: () => open(g), child: const Text('Open'))
            : FilledButton.tonal(
                onPressed: busy ? null : () => unlock(g),
                child: Text(busy ? '...' : 'Unlock')),
      ),
    );
  }
}
