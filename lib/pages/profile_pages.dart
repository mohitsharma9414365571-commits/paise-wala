import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart' show pwBlue, pwNavy, pwMuted, pwGreen, pwPaleBlue, showInfo;
import '../services/paise_wala_service.dart';
import 'wallet_widgets.dart';

/// Change this to your real support address.
const String kSupportEmail = 'official.paise.wala@gmail.com';

String formatDate(dynamic value) {
  final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (d == null) return '';
  final h = d.hour.toString().padLeft(2, '0');
  final m = d.minute.toString().padLeft(2, '0');
  return '${d.day}/${d.month}/${d.year}  $h:$m';
}

Widget _centerMessage(String text) => Padding(
      padding: const EdgeInsets.all(30),
      child: Center(child: Text(text, textAlign: TextAlign.center)),
    );

// ---------------------------------------------------------------------------
// Reward history: every earning (Game Coins + Unlock Coins from ads)
// ---------------------------------------------------------------------------
class _RewardEntry {
  _RewardEntry(this.at, this.title, this.subtitle, this.amount, this.unlock);

  final DateTime at;
  final String title;
  final String subtitle;
  final int amount;
  final bool unlock;
}

class RewardHistoryPage extends StatefulWidget {
  const RewardHistoryPage({super.key});

  @override
  State<RewardHistoryPage> createState() => _RewardHistoryPageState();
}

class _RewardHistoryPageState extends State<RewardHistoryPage> {
  final service = PaiseWalaService.instance;
  List<_RewardEntry> entries = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final game = await service.getTransactions();
      final unlock = await service.getUnlockTransactions();
      final list = <_RewardEntry>[];
      final epoch = DateTime.fromMillisecondsSinceEpoch(0);

      for (final t in game) {
        final type = t['transaction_type']?.toString() ?? '';
        const titles = {
          'reward': 'Activity reward',
          'daily_bonus': 'Daily Bonus',
          'referral': 'Referral reward',
        };
        if (!titles.containsKey(type)) continue;
        list.add(_RewardEntry(
          DateTime.tryParse(t['created_at']?.toString() ?? '')?.toLocal() ??
              epoch,
          titles[type]!,
          t['description']?.toString() ?? '',
          (t['points'] as num?)?.toInt() ?? 0,
          false,
        ));
      }
      for (final t in unlock) {
        if (t['tx_type'] != 'ad_reward') continue;
        list.add(_RewardEntry(
          DateTime.tryParse(t['created_at']?.toString() ?? '')?.toLocal() ??
              epoch,
          'Rewarded ad',
          t['description']?.toString() ?? '',
          (t['coins'] as num?)?.toInt() ?? 0,
          true,
        ));
      }
      list.sort((a, b) => b.at.compareTo(a.at));

      if (!mounted) return;
      setState(() {
        entries = list;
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
    return Scaffold(
      appBar: AppBar(title: const Text('Reward history')),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (loading)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              _centerMessage(error!)
            else if (entries.isEmpty)
              _centerMessage('No rewards yet. Claim your Daily Bonus to start!')
            else
              ...entries.map((e) => CoinHistoryRow(
                    title: e.title,
                    subtitle: '${formatDate(e.at.toIso8601String())}'
                        '${e.subtitle.isEmpty ? '' : '  •  ${e.subtitle}'}',
                    amount:
                        '+ ${e.amount} ${e.unlock ? 'Unlock' : 'Game'} Coin${e.amount == 1 ? '' : 's'}',
                    positive: true,
                  )),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Redemption history
// ---------------------------------------------------------------------------
class RedemptionHistoryPage extends StatefulWidget {
  const RedemptionHistoryPage({super.key});

  @override
  State<RedemptionHistoryPage> createState() => _RedemptionHistoryPageState();
}

class _RedemptionHistoryPageState extends State<RedemptionHistoryPage> {
  final service = PaiseWalaService.instance;
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await service.getMyWithdrawals();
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

  Color statusColor(String s) {
    if (s == 'approved') return pwGreen;
    if (s == 'rejected') return Colors.red;
    return Colors.orange;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Redemption history')),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (loading)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              _centerMessage(error!)
            else if (items.isEmpty)
              _centerMessage('No redemption requests yet.')
            else
              ...items.map((w) {
                final status = w['status']?.toString() ?? 'pending';
                final points = (w['points'] as num?)?.toInt() ?? 0;
                final gift = w['method'] == 'play_gift_card';
                final dest =
                    (gift ? w['gift_card_email'] : w['upi_id'])?.toString();
                final note = w['admin_note']?.toString();
                return Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '₹${(points / 100).toStringAsFixed(0)} • ${gift ? 'Google Play gift card' : 'UPI'}',
                                style: const TextStyle(
                                  color: pwNavy,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Text(
                              status.toUpperCase(),
                              style: TextStyle(
                                color: statusColor(status),
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('$points Game Coins',
                            style: const TextStyle(fontSize: 12)),
                        if (dest != null && dest.isNotEmpty)
                          Text(dest,
                              style: const TextStyle(
                                  fontSize: 12, color: pwMuted)),
                        Text(formatDate(w['created_at']),
                            style: const TextStyle(
                                fontSize: 11, color: pwMuted)),
                        if (note != null && note.isNotEmpty)
                          Text('Note: $note',
                              style: const TextStyle(fontSize: 11)),
                        if (status == 'rejected')
                          const Text('Coins were refunded to your wallet.',
                              style: TextStyle(fontSize: 11, color: pwGreen)),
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

// ---------------------------------------------------------------------------
// Help & Support
// ---------------------------------------------------------------------------
class HelpSupportPage extends StatelessWidget {
  const HelpSupportPage({super.key});

  static const List<(String, String)> faqs = [
    (
      'How do I earn Game Coins?',
      'Claim the Daily Bonus every day, complete tasks and game activities, and invite friends. Activity rewards are credited after admin approval.',
    ),
    (
      'What are Unlock Coins?',
      'You earn 1 Unlock Coin for each rewarded ad you watch completely. 1 Unlock Coin unlocks 1 game. Unlock Coins cannot be withdrawn or converted to cash.',
    ),
    (
      'How do redemptions work?',
      '100 Game Coins = ₹1. Choose UPI or a Google Play gift card, pick an amount and submit. You can make 1 redemption per day and an admin approves it.',
    ),
    (
      'My redemption was rejected. What now?',
      'Your coins are refunded automatically. Check the note in Redemption history, correct the details and try again.',
    ),
    (
      'Why can I not log in on a second Gmail?',
      'Only one Gmail account is allowed per device to prevent fraud.',
    ),
    (
      'Why is my daily streak reset?',
      'The streak resets to Day 1 if you miss a day. Days are counted in India Standard Time.',
    ),
  ];

  Future<void> emailSupport(BuildContext context) async {
    final uri = Uri(
      scheme: 'mailto',
      path: kSupportEmail,
      queryParameters: {'subject': 'Paise Wala support'},
    );
    final ok = await launchUrl(uri);
    if (!ok && context.mounted) {
      showInfo(context, 'Could not open an email app. Write to $kSupportEmail');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Frequently asked questions',
            style: TextStyle(
              color: pwNavy,
              fontWeight: FontWeight.w900,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 8),
          ...faqs.map((f) => Card(
                child: ExpansionTile(
                  title: Text(
                    f.$1,
                    style: const TextStyle(
                      color: pwNavy,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedAlignment: Alignment.centerLeft,
                  children: [Text(f.$2)],
                ),
              )),
          const SizedBox(height: 16),
          const Text(
            'Contact us',
            style: TextStyle(
              color: pwNavy,
              fontWeight: FontWeight.w900,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.email_outlined, color: pwBlue),
              title: const Text('Email support'),
              subtitle: const Text(kSupportEmail),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => emailSupport(context),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Please include your registered Gmail and a short description of the problem.',
              style: TextStyle(color: pwMuted, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// About + Privacy Policy + Terms
// ---------------------------------------------------------------------------
class PolicyPage extends StatelessWidget {
  const PolicyPage({super.key, required this.title, required this.sections});

  final String title;
  final List<(String, String)> sections;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          for (final s in sections) ...[
            Text(
              s.$1,
              style: const TextStyle(
                color: pwNavy,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            Text(s.$2),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const List<(String, String)> privacy = [
    (
      'What we collect',
      'Your Google account name, email and profile photo; a device identifier used only to enforce one Gmail account per device; and your activity in the app (coins, daily bonus, redemptions, unlocked games).',
    ),
    (
      'Ads',
      'Rewarded ads are served by Google AdMob, which may use advertising identifiers as described in Google\'s own privacy policy.',
    ),
    (
      'How we use it',
      'To run your account, verify rewards, prevent fraud and process redemptions. We do not sell your personal data.',
    ),
    (
      'Your choices',
      'You can delete your account from Settings. This removes your account, coins and history.',
    ),
  ];

  static const List<(String, String)> terms = [
    (
      'Rewards',
      'Rewards are subject to verification and admin approval. We may reject or reverse rewards obtained through fraud, automation or abuse.',
    ),
    (
      'Coins',
      'Game Coins (100 = ₹1) can be redeemed as UPI cash or Google Play gift cards, one redemption per day. Unlock Coins only unlock games inside the app and have no cash value.',
    ),
    (
      'One account per device',
      'Only one Gmail account is allowed per device. Accounts that violate this may be blocked.',
    ),
    (
      'Changes',
      'We may update reward rates, limits and these terms. Continued use means you accept the changes.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About Paise Wala')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Icon(Icons.savings_outlined, size: 64, color: pwBlue),
          const SizedBox(height: 10),
          const Text(
            'Paise Wala',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: pwNavy,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snapshot) {
              final info = snapshot.data;
              return Text(
                info == null
                    ? ''
                    : 'Version ${info.version} (${info.buildNumber})',
                textAlign: TextAlign.center,
                style: const TextStyle(color: pwMuted),
              );
            },
          ),
          const SizedBox(height: 14),
          const Text(
            'Earn Game Coins with daily bonuses, tasks and referrals, watch ads to earn Unlock Coins and unlock games, and redeem your coins securely.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          Card(
            child: ListTile(
              leading: const Icon(Icons.privacy_tip_outlined, color: pwBlue),
              title: const Text('Privacy Policy'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const PolicyPage(
                    title: 'Privacy Policy',
                    sections: privacy,
                  ),
                ),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.description_outlined, color: pwBlue),
              title: const Text('Terms & Conditions'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const PolicyPage(
                    title: 'Terms & Conditions',
                    sections: terms,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final service = PaiseWalaService.instance;
  bool notifications = true;
  bool sound = true;
  bool haptics = true;
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    loadPrefs();
  }

  Future<void> loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      notifications = prefs.getBool('pref_notifications') ?? true;
      sound = prefs.getBool('pref_sound') ?? true;
      haptics = prefs.getBool('pref_haptics') ?? true;
      loaded = true;
    });
  }

  Future<void> setPref(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    // Give immediate, real device feedback when the user changes a setting.
    if (value && key == 'pref_haptics') {
      await HapticFeedback.selectionClick();
    } else if (value && key == 'pref_sound') {
      await SystemSound.play(SystemSoundType.click);
    }
    if (mounted) {
      final label = key == 'pref_notifications'
          ? 'Notifications preference'
          : key == 'pref_sound'
              ? 'Sound preference'
              : 'Haptics preference';
      showInfo(context, '$label ${value ? 'enabled' : 'disabled'}.');
    }
  }

  Future<void> deleteAccount() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This permanently deletes your account, coins and history. '
              'Type DELETE to confirm.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Type DELETE'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim() == 'DELETE') Navigator.pop(ctx, true);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      await service.deleteMyAccount();
      try {
        await service.db.auth.signOut(scope: SignOutScope.local);
      } catch (_) {
        // The account is already gone; local sign-out is best effort.
      }
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      showInfo(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = service.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Account',
            style: TextStyle(
              color: pwNavy,
              fontWeight: FontWeight.w900,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.email_outlined, color: pwBlue),
              title: Text(user?.email ?? 'Not signed in'),
              subtitle: const Text('Signed in with Google'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.badge_outlined, color: pwBlue),
              title: const Text('User ID'),
              subtitle: Text(user?.id ?? '-'),
              trailing: IconButton(
                icon: const Icon(Icons.copy, size: 18),
                onPressed: user == null
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(text: user.id));
                        if (!context.mounted) return;
                        showInfo(context, 'User ID copied');
                      },
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Preferences',
            style: TextStyle(
              color: pwNavy,
              fontWeight: FontWeight.w900,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Notifications'),
                  subtitle: const Text('Reward and redemption updates'),
                  value: notifications,
                  onChanged: !loaded
                      ? null
                      : (v) {
                          setState(() => notifications = v);
                          setPref('pref_notifications', v);
                        },
                ),
                SwitchListTile(
                  title: const Text('Sound'),
                  value: sound,
                  onChanged: !loaded
                      ? null
                      : (v) {
                          setState(() => sound = v);
                          setPref('pref_sound', v);
                        },
                ),
                SwitchListTile(
                  title: const Text('Haptics'),
                  value: haptics,
                  onChanged: !loaded
                      ? null
                      : (v) {
                          setState(() => haptics = v);
                          setPref('pref_haptics', v);
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Privacy',
            style: TextStyle(
              color: pwNavy,
              fontWeight: FontWeight.w900,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            color: pwPaleBlue,
            child: ListTile(
              leading: const Icon(Icons.delete_forever, color: Colors.red),
              title: const Text(
                'Delete account',
                style: TextStyle(color: Colors.red),
              ),
              subtitle: const Text('Permanently remove your data'),
              onTap: deleteAccount,
            ),
          ),
        ],
      ),
    );
  }
}
