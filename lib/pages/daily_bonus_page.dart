import 'package:material_ui/material_ui.dart';
import '../main.dart' show pwBlue, pwNavy, pwMuted, pwGreen, pwPaleBlue;
import '../services/paise_wala_service.dart';

/// 7-day streak strip: claimed, current (today) and upcoming days.
class DailyStreakStrip extends StatelessWidget {
  const DailyStreakStrip({
    super.key,
    required this.rewards,
    required this.claimedUpto,
    required this.currentDay,
    required this.claimedToday,
  });

  final List<int> rewards;
  final int claimedUpto;
  final int currentDay;
  final bool claimedToday;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(rewards.length, (i) {
        final day = i + 1;
        final claimed = day <= claimedUpto;
        final current = !claimedToday && day == currentDay;
        final label = claimed ? 'Claimed' : (current ? 'Today' : 'Upcoming');
        return Container(
          width: 76,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: claimed
                ? pwGreen.withValues(alpha: .10)
                : (current ? pwPaleBlue : Colors.white),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: claimed
                  ? pwGreen
                  : (current ? pwBlue : const Color(0xFFE4EDF7)),
              width: current ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Text('Day $day',
                  style: const TextStyle(
                      color: pwNavy, fontWeight: FontWeight.w800, fontSize: 12)),
              const SizedBox(height: 4),
              Icon(
                claimed ? Icons.check_circle : Icons.monetization_on_outlined,
                color: claimed ? pwGreen : pwBlue,
              ),
              const SizedBox(height: 4),
              Text('${rewards[i]} coins',
                  style: const TextStyle(color: pwNavy, fontSize: 11)),
              Text(label,
                  style: TextStyle(
                      color: claimed ? pwGreen : pwMuted, fontSize: 10)),
            ],
          ),
        );
      }),
    );
  }
}

class DailyBonusPage extends StatefulWidget {
  const DailyBonusPage({super.key});

  @override
  State<DailyBonusPage> createState() => _DailyBonusPageState();
}

class _DailyBonusPageState extends State<DailyBonusPage> {
  final service = PaiseWalaService.instance;
  Map<String, dynamic>? status;
  bool loading = true;
  bool claiming = false;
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
      final s = await service.getDailyBonusStatus();
      if (!mounted) return;
      setState(() {
        status = s;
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

  Future<void> claim() async {
    if (claiming) return;
    setState(() => claiming = true);
    try {
      final r = await service.claimDailyBonus();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'Day ${r['streak_day']} claimed: +${r['coins']} Game Coins'),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(friendlyError(e)),
        behavior: SnackBarBehavior.floating,
      ));
    }
    if (!mounted) return;
    setState(() => claiming = false);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final s = status;
    final rewards = s == null
        ? <int>[]
        : (s['rewards'] as List).map((e) => (e as num).toInt()).toList();
    final claimedToday = s?['claimed_today'] == true;
    final claimedUpto = (s?['claimed_upto'] as num?)?.toInt() ?? 0;
    final currentDay = (s?['current_day'] as num?)?.toInt() ?? 1;

    return Scaffold(
      appBar: AppBar(title: const Text('Daily Bonus')),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'Claim every day to build a 7-day streak.',
              style: TextStyle(color: pwNavy, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Rewards go to your withdrawable Game Coins. Miss a day and the streak restarts at Day 1 (India time).',
              style: TextStyle(color: pwMuted, fontSize: 12),
            ),
            const SizedBox(height: 16),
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
                    Text(error!, textAlign: TextAlign.center),
                    TextButton(onPressed: load, child: const Text('Retry')),
                  ]),
                ),
              )
            else ...[
              DailyStreakStrip(
                rewards: rewards,
                claimedUpto: claimedUpto,
                currentDay: currentDay,
                claimedToday: claimedToday,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: (claimedToday || claiming) ? null : claim,
                child: Text(claimedToday
                    ? 'Come back tomorrow'
                    : claiming
                        ? 'Claiming...'
                        : 'Claim Day $currentDay (+${rewards.isEmpty ? 0 : rewards[currentDay - 1]} coins)'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
