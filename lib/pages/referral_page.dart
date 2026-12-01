import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../main.dart' show pwBlue, pwNavy, pwMuted, pwPaleBlue, showInfo;
import '../services/paise_wala_service.dart';

class ReferralPage extends StatefulWidget {
  const ReferralPage({super.key});

  @override
  State<ReferralPage> createState() => _ReferralPageState();
}

class _ReferralPageState extends State<ReferralPage> {
  final service = PaiseWalaService.instance;
  final codeController = TextEditingController();
  Map<String, dynamic>? stats;
  bool loading = true;
  bool applying = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    codeController.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final s = await service.getReferralStats();
      if (!mounted) return;
      setState(() {
        stats = s;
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

  String get code => stats?['code']?.toString() ?? '';
  int get reward => (stats?['reward_coins'] as num?)?.toInt() ?? 0;
  int get requiredClaims => (stats?['required_claims'] as num?)?.toInt() ?? 0;

  Future<void> copyCode() async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    showInfo(context, 'Referral code copied');
  }

  Future<void> shareCode() async {
    await Share.share(
      'Join Paise Wala and earn rewards! Use my referral code $code '
      'when you sign up.',
    );
  }

  Future<void> applyCode() async {
    final value = codeController.text.trim();
    if (value.isEmpty) {
      showInfo(context, 'Enter a referral code.');
      return;
    }
    setState(() => applying = true);
    try {
      await service.applyReferralCode(value);
      if (!mounted) return;
      showInfo(context, 'Referral code applied.');
      codeController.clear();
      await load();
    } catch (e) {
      if (!mounted) return;
      showInfo(context, friendlyError(e));
    }
    if (!mounted) return;
    setState(() => applying = false);
  }

  Widget statTile(String label, String value) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: pwNavy,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(color: pwMuted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return Scaffold(
      appBar: AppBar(title: const Text('Refer & Earn')),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 10),
            const Icon(Icons.card_giftcard, size: 72, color: pwBlue),
            const SizedBox(height: 12),
            const Text(
              'Invite friends',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: pwNavy,
                fontSize: 24,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            if (s != null)
              Text(
                'Earn $reward Game Coins when a friend joins with your code '
                'and claims the Daily Bonus on $requiredClaims different days.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: pwMuted),
              ),
            const SizedBox(height: 20),
            if (loading)
              const Center(child: CircularProgressIndicator())
            else if (error != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(error!, textAlign: TextAlign.center),
                      TextButton(onPressed: load, child: const Text('Retry')),
                    ],
                  ),
                ),
              )
            else if (s != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      const Text(
                        'Your referral code',
                        style: TextStyle(color: pwMuted),
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        code,
                        style: const TextStyle(
                          color: pwNavy,
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: copyCode,
                        icon: const Icon(Icons.copy, size: 18),
                        label: const Text('Copy code'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: shareCode,
                icon: const Icon(Icons.share),
                label: const Text('Invite friends'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  statTile('Friends joined', '${s['total'] ?? 0}'),
                  statTile('Completed', '${s['qualified'] ?? 0}'),
                  statTile('Coins earned', '${s['earned_coins'] ?? 0}'),
                ],
              ),
              if (s['already_referred'] != true) ...[
                const SizedBox(height: 16),
                const Text(
                  'Have a friend\'s code?',
                  style: TextStyle(
                    color: pwNavy,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: codeController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Referral code'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: applying ? null : applyCode,
                  child: Text(applying ? 'Applying...' : 'Apply code'),
                ),
              ],
              const SizedBox(height: 20),
              const Text(
                'How it works',
                style: TextStyle(
                  color: pwNavy,
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
              const ListTile(
                leading: CircleAvatar(
                  backgroundColor: pwPaleBlue,
                  child: Text('1'),
                ),
                title: Text('Share your referral code'),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: pwPaleBlue,
                  child: Text('2'),
                ),
                title: Text(
                  'Friend signs up, enters your code and claims the Daily Bonus on $requiredClaims days',
                ),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: pwPaleBlue,
                  child: Text('3'),
                ),
                title: Text('Server verifies and you get $reward Game Coins'),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Self-referrals and referrals from the same device are blocked.',
                  style: TextStyle(color: pwMuted, fontSize: 11),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
