import 'dart:async';
import 'google_auth_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'supabase_config.dart';
import 'admin_page.dart';
import 'services/paise_wala_service.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';
import 'pages/activity_list_page.dart';
import 'pages/daily_bonus_page.dart';
import 'pages/games_page.dart';
import 'pages/wallet_widgets.dart';
import 'pages/watch_ad_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseConfig.initialize();
  unawaited(MobileAds.instance.initialize());
  runApp(const PaiseWalaApp());
}

const Color pwBlue = Color(0xFF0879E8);
const Color pwDeepBlue = Color(0xFF0756C8);
const Color pwNavy = Color(0xFF102B59);
const Color pwPaleBlue = Color(0xFFE8F4FF);
const Color pwBackground = Color(0xFFF4F9FF);
const Color pwMuted = Color(0xFF687B96);
const Color pwGreen = Color(0xFF159B62);

class PaiseWalaApp extends StatelessWidget {
  const PaiseWalaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Paise Wala',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: pwBackground,
        colorScheme: ColorScheme.fromSeed(
          seedColor: pwBlue,
          primary: pwBlue,
          surface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: pwBackground,
          foregroundColor: pwNavy,
          centerTitle: false,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE4EDF7)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE4EDF7)),
          ),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

void showInfo(BuildContext context, [String message = 'This feature will be connected during backend setup.']) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
  );
}

class MainShell extends StatefulWidget {
  const MainShell({super.key, this.isAdmin = false});

  final bool isAdmin;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const HomePage(),
      const WalletPage(),
      const ProfilePage(),
      if (widget.isAdmin) const AdminPage(),
    ];

    final destinations = <NavigationDestination>[
      const NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home),
        label: 'Home',
      ),
      const NavigationDestination(
        icon: Icon(Icons.account_balance_wallet_outlined),
        selectedIcon: Icon(Icons.account_balance_wallet),
        label: 'Wallet',
      ),
      const NavigationDestination(
        icon: Icon(Icons.person_outline),
        selectedIcon: Icon(Icons.person),
        label: 'Profile',
      ),
      if (widget.isAdmin)
        const NavigationDestination(
          icon: Icon(Icons.admin_panel_settings_outlined),
          selectedIcon: Icon(Icons.admin_panel_settings),
          label: 'Admin',
        ),
    ];

    if (selectedIndex >= pages.length) selectedIndex = 0;

    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() => selectedIndex = index);
        },
        destinations: destinations,
      ),
    );
  }
}

class PageHeading extends StatelessWidget {
  const PageHeading(this.title, this.subtitle, {super.key});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: pwNavy)),
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(color: pwMuted, fontSize: 13)),
      ],
    );
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 42});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: pwBlue,
        borderRadius: BorderRadius.circular(size * .30),
      ),
      alignment: Alignment.center,
      child: Text('P', style: TextStyle(color: Colors.white, fontSize: size * .58, fontWeight: FontWeight.w900)),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final service = PaiseWalaService.instance;
  late Future<Map<String, dynamic>?> walletFuture;

  @override
  void initState() {
    super.initState();
    walletFuture = service.getWallet();
  }

  void _open(BuildContext context, Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  void refreshWallet() {
    setState(() {
      walletFuture = service.getWallet();
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = service.currentUser;
    final metadata = user?.userMetadata ?? {};
    final name = (metadata['name'] ??
            metadata['full_name'] ??
            'there')
        .toString()
        .split(' ')
        .first;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => refreshWallet(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(17, 10, 17, 24),
          children: [
            Row(
              children: [
                const BrandMark(),
                const SizedBox(width: 10),
                const Text(
                  'Paise Wala',
                  style: TextStyle(
                    color: pwNavy,
                    fontWeight: FontWeight.w900,
                    fontSize: 21,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => showInfo(
                    context,
                    'No new notifications.',
                  ),
                  icon: const Icon(
                    Icons.notifications_none,
                    color: pwNavy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            Text(
              'Hi, $name! 👋',
              style: const TextStyle(
                color: pwNavy,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const Text(
              'Explore activities and rewards at your own pace.',
              style: TextStyle(color: pwMuted),
            ),
            const SizedBox(height: 17),

            FutureBuilder<Map<String, dynamic>?>(
              future: walletFuture,
              builder: (context, snapshot) {
                final points =
                    (snapshot.data?['points_balance'] as num?)
                            ?.toInt() ??
                        0;
                final unlockCoins =
                    (snapshot.data?['unlock_balance'] as num?)
                            ?.toInt() ??
                        0;

                return Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1599F5), pwDeepBlue],
                    ),
                    borderRadius: BorderRadius.circular(23),
                    boxShadow: [
                      BoxShadow(
                        color: pwBlue.withValues(alpha: .18),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Game Coins (withdrawable)',
                        style: TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        snapshot.connectionState ==
                                ConnectionState.waiting
                            ? 'Loading...'
                            : snapshot.hasError
                                ? 'Unable to load'
                                : '$points coins',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '100 coins = ₹1  •  Unlock Coins: $unlockCoins',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              snapshot.hasError
                                  ? 'Please refresh to retry'
                                  : 'Withdraw your Game Coins via UPI',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          if (snapshot.hasError)
                            IconButton(
                              onPressed: refreshWallet,
                              icon: const Icon(
                                Icons.refresh,
                                color: Colors.white,
                              ),
                            ),
                          FilledButton.tonal(
                            onPressed: () => _open(
                              context,
                              const RedeemPage(),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: pwBlue,
                            ),
                            child: const Text('Withdraw'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),

            const SizedBox(height: 20),
            const Text(
              'Quick actions',
              style: TextStyle(
                color: pwNavy,
                fontWeight: FontWeight.w900,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 10),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.02,
              children: [
                _QuickTile(
                  icon: Icons.calendar_month,
                  label: 'Daily Bonus',
                  onTap: () => _open(context, const DailyBonusPage()),
                ),
                _QuickTile(
                  icon: Icons.task_alt,
                  label: 'Tasks',
                  onTap: () => _open(
                    context,
                    const ActivityListPage(category: 'task', title: 'Tasks'),
                  ),
                ),
                _QuickTile(
                  icon: Icons.ondemand_video,
                  label: 'Watch Ad',
                  onTap: () => _open(context, const WatchAdPage()),
                ),
                _QuickTile(
                  icon: Icons.sports_esports,
                  label: 'Games',
                  onTap: () => _open(context, const GamesPage()),
                ),
                _QuickTile(
                  icon: Icons.poll,
                  label: 'Surveys',
                  onTap: () => _open(
                    context,
                    const ActivityListPage(category: 'survey', title: 'Surveys'),
                  ),
                ),
                _QuickTile(
                  icon: Icons.people_alt,
                  label: 'Refer & Earn',
                  onTap: () => _open(context, const ReferralPage()),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                color: pwPaleBlue,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Daily rewards & games',
                          style: TextStyle(
                            color: pwNavy,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Claim your daily bonus and watch ads to unlock new games.',
                          style: TextStyle(
                            color: pwMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.card_giftcard,
                    color: pwBlue,
                    size: 42,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE4EDF7)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(backgroundColor: pwPaleBlue, child: Icon(icon, color: pwBlue)),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(color: pwNavy, fontSize: 11, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  final service = PaiseWalaService.instance;

  int gameCoins = 0;
  int unlockCoins = 0;
  List<Map<String, dynamic>> transactions = [];
  List<Map<String, dynamic>> unlockTransactions = [];
  List<Map<String, dynamic>> withdrawals = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadWallet();
  }

  Future<void> loadWallet() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final wallet = await service.getWallet();
      final history = await service.getTransactions();
      final unlockHistory = await service.getUnlockTransactions();
      final myWithdrawals = await service.getMyWithdrawals();

      if (!mounted) return;

      setState(() {
        gameCoins = (wallet?['points_balance'] as num?)?.toInt() ?? 0;
        unlockCoins = (wallet?['unlock_balance'] as num?)?.toInt() ?? 0;
        transactions = history;
        unlockTransactions = unlockHistory;
        withdrawals = myWithdrawals;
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

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
            color: pwNavy,
            fontWeight: FontWeight.w900,
            fontSize: 17,
          ),
        ),
      );

  Widget _empty(String text) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Center(child: Text(text)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final earned = unlockTransactions
        .where((t) => t['tx_type'] != 'game_unlock')
        .toList();
    final spent = unlockTransactions
        .where((t) => t['tx_type'] == 'game_unlock')
        .toList();

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: loadWallet,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(17, 18, 17, 22),
          children: [
            const PageHeading(
              'Wallet',
              'Your rewards wallet',
            ),
            const SizedBox(height: 18),
            WalletBalanceCards(
              gameCoins: gameCoins,
              unlockCoins: unlockCoins,
              loading: loading,
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.redeem, color: pwBlue),
                title: const Text('Withdraw Game Coins'),
                subtitle: const Text('UPI withdrawal • admin approval'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const RedeemPage(),
                    ),
                  );
                  if (mounted) loadWallet();
                },
              ),
            ),
            if (loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(25),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (error != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Text('Unable to load wallet: $error'),
                      TextButton(
                        onPressed: loadWallet,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              _heading('Withdrawal history'),
              if (withdrawals.isEmpty)
                _empty('No withdrawal requests yet.')
              else
                ...withdrawals.map((w) {
                  final status = w['status']?.toString() ?? 'pending';
                  final points = (w['points'] as num?)?.toInt() ?? 0;
                  final upi = w['upi_id']?.toString();
                  return _TransactionRow(
                    icon: Icons.account_balance_wallet_outlined,
                    title: status.toUpperCase(),
                    subtitle: [
                      '₹${(points / 100).toStringAsFixed(2)}',
                      if (upi != null) upi,
                      if (w['admin_note'] != null) w['admin_note'].toString(),
                    ].join(' • '),
                    amount: '$points coins',
                    positive: status == 'approved',
                  );
                }),
              _heading('Game Coins history'),
              if (transactions.isEmpty)
                _empty('No transactions yet.')
              else
                ...transactions.map((tx) {
                  final type =
                      tx['transaction_type']?.toString() ?? 'reward';
                  final points = (tx['points'] as num?)?.toInt() ?? 0;
                  final positive = type == 'reward' ||
                      type == 'withdrawal_refund' ||
                      type == 'daily_bonus';
                  return _TransactionRow(
                    icon: positive
                        ? Icons.add_circle_outline
                        : Icons.remove_circle_outline,
                    title: type.replaceAll('_', ' '),
                    subtitle: tx['description']?.toString() ?? '',
                    amount: '${positive ? '+' : '-'} $points coins',
                    positive: positive,
                  );
                }),
              _heading('Unlock Coins earned'),
              if (earned.isEmpty)
                _empty('No Unlock Coins earned yet.')
              else
                ...earned.map((t) => CoinHistoryRow(
                      title: (t['tx_type']?.toString() ?? '')
                          .replaceAll('_', ' '),
                      subtitle: t['description']?.toString() ?? '',
                      amount: '+ ${t['coins']}',
                      positive: true,
                    )),
              _heading('Unlock Coins spent'),
              if (spent.isEmpty)
                _empty('No Unlock Coins spent yet.')
              else
                ...spent.map((t) => CoinHistoryRow(
                      title: 'game unlock',
                      subtitle: t['description']?.toString() ?? '',
                      amount: '- ${t['coins']}',
                      positive: false,
                    )),
              const SizedBox(height: 10),
              const Text(
                'Unlock Coins cannot be withdrawn, transferred or converted to cash or gift cards.',
                style: TextStyle(color: pwMuted, fontSize: 11),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.icon, required this.title, required this.subtitle, required this.amount, required this.positive});
  final IconData icon;
  final String title;
  final String subtitle;
  final String amount;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: Colors.white,
        child: ListTile(
          leading: CircleAvatar(backgroundColor: pwPaleBlue, child: Icon(icon, color: pwBlue)),
          title: Text(title, style: const TextStyle(color: pwNavy, fontWeight: FontWeight.w700, fontSize: 13)),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
          trailing: Text(amount, style: TextStyle(color: positive ? pwGreen : pwMuted, fontWeight: FontWeight.w900, fontSize: 12)),
        ),
      ),
    );
  }
}

class ReferralPage extends StatelessWidget {
  const ReferralPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Refer & Earn')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 20),
          const Icon(Icons.card_giftcard, size: 84, color: pwBlue),
          const SizedBox(height: 15),
          const Text('Invite friends', textAlign: TextAlign.center, style: TextStyle(color: pwNavy, fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text('Share your demo referral code. Tracking will be added with backend setup.', textAlign: TextAlign.center, style: TextStyle(color: pwMuted)),
          const SizedBox(height: 22),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Column(
                children: [
                  Text('Your demo referral code', style: TextStyle(color: pwMuted)),
                  SizedBox(height: 8),
                  Text('PAISE123', style: TextStyle(color: pwNavy, fontSize: 25, fontWeight: FontWeight.w900)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 15),
          FilledButton.icon(onPressed: () => showInfo(context, 'Invite sharing will be enabled later.'), icon: const Icon(Icons.share), label: const Text('Invite friends')),
          const SizedBox(height: 20),
          const Text('How it will work', style: TextStyle(color: pwNavy, fontWeight: FontWeight.w900, fontSize: 17)),
          const ListTile(leading: CircleAvatar(backgroundColor: pwPaleBlue, child: Text('1')), title: Text('Share your referral code')),
          const ListTile(leading: CircleAvatar(backgroundColor: pwPaleBlue, child: Text('2')), title: Text('Friend joins and completes eligible steps')),
          const ListTile(leading: CircleAvatar(backgroundColor: pwPaleBlue, child: Text('3')), title: Text('Server verifies eligibility')),
        ],
      ),
    );
  }
}

class RedeemPage extends StatefulWidget {
  const RedeemPage({super.key});

  @override
  State<RedeemPage> createState() => _RedeemPageState();
}

class _RedeemPageState extends State<RedeemPage> {
  final service = PaiseWalaService.instance;
  final upiController = TextEditingController();
  final coinsController = TextEditingController();
  int balance = 0;
  bool loading = true;
  bool submitting = false;

  @override
  void initState() {
    super.initState();
    loadBalance();
  }

  @override
  void dispose() {
    upiController.dispose();
    coinsController.dispose();
    super.dispose();
  }

  Future<void> loadBalance() async {
    try {
      final wallet = await service.getWallet();
      if (!mounted) return;
      setState(() {
        balance = (wallet?['points_balance'] as num?)?.toInt() ?? 0;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      showInfo(context, friendlyError(e));
    }
  }

  Future<void> submit() async {
    final coins = int.tryParse(coinsController.text.trim());
    final upi = upiController.text.trim();
    if (coins == null || coins <= 0) {
      showInfo(context, 'Enter a valid number of coins.');
      return;
    }
    if (upi.isEmpty) {
      showInfo(context, 'Enter your UPI ID.');
      return;
    }
    setState(() => submitting = true);
    try {
      await service.requestWithdrawalUpi(coins, upi);
      if (!mounted) return;
      showInfo(context, 'Withdrawal requested. Waiting for admin approval.');
      coinsController.clear();
      await loadBalance();
    } catch (e) {
      if (!mounted) return;
      showInfo(context, friendlyError(e));
    }
    if (!mounted) return;
    setState(() => submitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final coins = int.tryParse(coinsController.text.trim()) ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Withdraw')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            color: pwPaleBlue,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Available Game Coins',
                      style: TextStyle(color: pwMuted)),
                  Text(
                    loading ? 'Loading...' : '$balance coins',
                    style: const TextStyle(
                      color: pwNavy,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    '≈ ₹${(balance / 100).toStringAsFixed(2)}  •  100 coins = ₹1',
                    style: const TextStyle(color: pwMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: upiController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'UPI ID',
              hintText: 'name@bank',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: coinsController,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Game Coins to withdraw',
              helperText: 'Min 1000 (multiples of 100)  •  ₹${(coins / 100).toStringAsFixed(2)}',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: (submitting || loading) ? null : submit,
            child: Text(submitting ? 'Submitting...' : 'Request withdrawal'),
          ),
          const SizedBox(height: 10),
          const Text(
            'Coins are deducted when you request. If an admin rejects the request, they are refunded automatically. Only Game Coins can be withdrawn; Unlock Coins cannot.',
            style: TextStyle(color: pwMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final service = PaiseWalaService.instance;
  late Future<Map<String, dynamic>?> profileFuture;

  static const rows = <(String, IconData)>[
    ('Reward history', Icons.history),
    ('Redemption history', Icons.account_balance_wallet_outlined),
    ('Refer & Earn', Icons.people_outline),
    ('Help & Support', Icons.support_agent),
    ('About Paise Wala', Icons.info_outline),
    ('Settings', Icons.settings_outlined),
  ];

  @override
  void initState() {
    super.initState();
    profileFuture = service.getProfile();
  }

  Future<void> refreshProfile() async {
    setState(() {
      profileFuture = service.getProfile();
    });
    await profileFuture;
  }

  Future<void> logout() async {
    try {
      await service.signOut();
    } catch (e) {
      if (mounted) {
        showInfo(context, 'Sign out failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = service.currentUser;
    final metadata = user?.userMetadata ?? {};

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(17, 18, 17, 22),
        children: [
          const PageHeading('Profile', 'Manage your Paise Wala account'),
          const SizedBox(height: 18),
          FutureBuilder<Map<String, dynamic>?>(
            future: profileFuture,
            builder: (context, snapshot) {
              final profile = snapshot.data ?? {};
              final name = (profile['display_name'] ??
                      metadata['name'] ??
                      metadata['full_name'] ??
                      'User')
                  .toString();
              final email = (profile['email'] ?? user?.email ?? '')
                  .toString();
              final avatar = (profile['avatar_url'] ??
                      metadata['avatar_url'] ??
                      metadata['picture'] ??
                      '')
                  .toString();

              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.all(13),
                  leading: CircleAvatar(
                    radius: 27,
                    backgroundColor: pwPaleBlue,
                    backgroundImage:
                        avatar.isNotEmpty ? NetworkImage(avatar) : null,
                    child: avatar.isEmpty
                        ? const Icon(Icons.person, color: pwBlue, size: 30)
                        : null,
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(
                      color: pwNavy,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  subtitle: Text(email),
                  trailing: IconButton(
                    onPressed: refreshProfile,
                    icon: const Icon(Icons.refresh, color: pwBlue),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          ...rows.map((row) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: Icon(row.$2, color: pwBlue),
                    title: Text(row.$1),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      if (row.$1 == 'Refer & Earn') {
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const ReferralPage(),
                          ),
                        );
                      } else {
                        showInfo(
                          context,
                          '${row.$1} will be connected in the next step.',
                        );
                      }
                    },
                  ),
                ),
              )),
          OutlinedButton.icon(
            onPressed: logout,
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}


class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late Session? session;
  late final StreamSubscription<AuthState> authSubscription;

  @override
  void initState() {
    super.initState();
    final auth = Supabase.instance.client.auth;
    session = auth.currentSession;
    authSubscription = auth.onAuthStateChange.listen((data) {
      if (mounted) setState(() => session = data.session);
    });
  }

  @override
  void dispose() {
    authSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (session == null) return const GoogleLoginPage();
    return MainShell(
      isAdmin: Supabase.instance.client.auth.currentUser
              ?.appMetadata['role'] ==
          'admin',
    );
  }
}

class GoogleLoginPage extends StatefulWidget {
  const GoogleLoginPage({super.key});

  @override
  State<GoogleLoginPage> createState() => _GoogleLoginPageState();
}

class _GoogleLoginPageState extends State<GoogleLoginPage> {
  bool loading = false;
  static bool googleInitialized = false;

  Future<void> signInWithGoogle() async {
    if (loading) return;
    setState(() => loading = true);

    try {
      final google = GoogleSignIn.instance;

      if (!googleInitialized) {
        await google.initialize(
          serverClientId: GoogleAuthConfig.webClientId,
        );
        googleInitialized = true;
      }

      if (!google.supportsAuthenticate()) {
        throw Exception('Native Google sign-in is unavailable on this platform.');
      }

      final account = await google.authenticate();
      final idToken = account.authentication.idToken;

      if (idToken == null || idToken.isEmpty) {
        throw Exception('Google did not return an ID token. Check OAuth client configuration.');
      }

      final authorization = await account.authorizationClient.authorizeScopes(
        const ['email'],
      );

      final accessToken = authorization.accessToken;
      if (accessToken.isEmpty) {
        throw Exception('Google did not return an access token.');
      }

      await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Google login failed: $error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pwBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(25),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 65),
                const BrandMark(size: 105),
                const SizedBox(height: 35),
                const Text(
                  'Paise Wala',
                  style: TextStyle(
                    color: pwNavy,
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Earn rewards. Redeem securely.',
                  style: TextStyle(color: pwMuted, fontSize: 15),
                ),
                const SizedBox(height: 65),
                SizedBox(
                  width: double.infinity,
                  height: 58,
                  child: FilledButton.icon(
                    onPressed: loading ? null : signInWithGoogle,
                    icon: loading
                        ? const SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.g_mobiledata, size: 30),
                    label: Text(
                      loading ? 'Please wait...' : 'Continue with Google',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF00365C),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(17),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Sign in securely using your Google account.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: pwMuted, fontSize: 12),
                ),
                const SizedBox(height: 65),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
