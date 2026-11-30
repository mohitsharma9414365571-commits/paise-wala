import 'package:material_ui/material_ui.dart';
import '../main.dart' show pwBlue, pwDeepBlue, pwNavy, pwMuted, pwGreen;

/// Two completely separate balances: withdrawable Game Coins and
/// non-withdrawable Unlock Coins.
class WalletBalanceCards extends StatelessWidget {
  const WalletBalanceCards({
    super.key,
    required this.gameCoins,
    required this.unlockCoins,
    this.loading = false,
  });

  final int gameCoins;
  final int unlockCoins;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final rupees = (gameCoins / 100).toStringAsFixed(2);
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1599F5), pwDeepBlue],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Game Coins (withdrawable)',
                  style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 6),
              Text(
                loading ? 'Loading...' : '$gameCoins coins',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '100 coins = ₹1  •  Available to withdraw: ₹$rupees',
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE4EDF7)),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                backgroundColor: Color(0xFFE8F4FF),
                child: Icon(Icons.lock_open, color: pwBlue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Unlock Coins',
                        style: TextStyle(
                            color: pwNavy, fontWeight: FontWeight.w800)),
                    Text(
                      loading ? 'Loading...' : '$unlockCoins coins',
                      style: const TextStyle(
                        color: pwNavy,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Text(
                      'Cannot be withdrawn. Use only to unlock games.',
                      style: TextStyle(color: pwMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One row in a coin history list.
class CoinHistoryRow extends StatelessWidget {
  const CoinHistoryRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.positive,
  });

  final String title;
  final String subtitle;
  final String amount;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFE8F4FF),
          child: Icon(
            positive ? Icons.add_circle_outline : Icons.remove_circle_outline,
            color: pwBlue,
          ),
        ),
        title: Text(title,
            style: const TextStyle(
                color: pwNavy, fontWeight: FontWeight.w700, fontSize: 13)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
        trailing: Text(amount,
            style: TextStyle(
                color: positive ? pwGreen : pwMuted,
                fontWeight: FontWeight.w900,
                fontSize: 12)),
      ),
    );
  }
}
