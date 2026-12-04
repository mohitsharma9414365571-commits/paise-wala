import 'package:material_ui/material_ui.dart';
import '../main.dart' show pwBlue, pwNavy, pwMuted, pwPaleBlue, showInfo;
import '../services/paise_wala_service.dart';

/// Withdraw screen: UPI or Google Play gift card, fixed denominations.
/// 100 Game Coins = Rs 1, one redemption per day (enforced on the server).
class RedeemPage extends StatefulWidget {
  const RedeemPage({super.key});

  static const List<int> amounts = [
    10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 200, 500, 1000,
  ];

  @override
  State<RedeemPage> createState() => _RedeemPageState();
}

class _RedeemPageState extends State<RedeemPage> {
  final service = PaiseWalaService.instance;
  String method = 'upi';
  int balance = 0;
  bool loading = true;
  bool submitting = false;

  bool get isUpi => method == 'upi';

  @override
  void initState() {
    super.initState();
    loadBalance();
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

  Future<void> redeem(int rupees) async {
    final coins = rupees * 100;
    final controller = TextEditingController();
    final destination = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Redeem ₹$rupees'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$coins Game Coins will be deducted now. '
                'They are refunded automatically if the request is rejected.'),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: isUpi ? 'UPI ID' : 'Email for Google Play code',
                hintText: isUpi ? 'name@bank' : 'you@gmail.com',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (destination == null || !mounted) return;
    if (destination.isEmpty) {
      showInfo(context, isUpi ? 'Enter your UPI ID.' : 'Enter your email.');
      return;
    }
    if (isUpi &&
        (destination.length < 5 ||
            destination.length > 100 ||
            !RegExp(r'^[A-Za-z0-9._-]+@[A-Za-z]+$').hasMatch(destination))) {
      showInfo(context, 'Enter a valid UPI ID, for example name@okaxis.');
      return;
    }
    if (!isUpi &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(destination)) {
      showInfo(context, 'Enter a valid email address.');
      return;
    }

    setState(() => submitting = true);
    try {
      await service.requestRedemption(
        amountRupees: rupees,
        method: method,
        destination: destination,
      );
      if (!mounted) return;
      showInfo(context, 'Request submitted. Waiting for admin approval.');
      await loadBalance();
    } catch (e) {
      if (!mounted) return;
      showInfo(context, friendlyError(e));
    }
    if (!mounted) return;
    setState(() => submitting = false);
  }

  Widget methodButton(String value, String label) {
    final selected = method == value;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(30),
    );
    return Expanded(
      child: selected
          ? FilledButton(
              onPressed: () => setState(() => method = value),
              style: FilledButton.styleFrom(shape: shape),
              child: Text(label),
            )
          : OutlinedButton(
              onPressed: () => setState(() => method = value),
              style: OutlinedButton.styleFrom(shape: shape),
              child: Text(label),
            ),
    );
  }

  Widget amountCard(int rupees, double width) {
    final coins = rupees * 100;
    final enabled = balance >= coins && !submitting && !loading;
    return SizedBox(
      width: width,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Card(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? () => redeem(rupees) : null,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 30,
                      backgroundColor: pwPaleBlue,
                      child: Icon(
                        isUpi
                            ? Icons.account_balance_wallet_outlined
                            : Icons.card_giftcard,
                        color: pwBlue,
                        size: 30,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF1D6),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.monetization_on,
                            size: 18,
                            color: Color(0xFFE5A91C),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$coins',
                            style: const TextStyle(
                              color: pwNavy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isUpi ? '₹$rupees UPI Cash' : '₹$rupees eGift Card',
                    style: const TextStyle(
                      color: pwNavy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Withdraw')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = (constraints.maxWidth - 10) / 2;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Card(
                  color: pwPaleBlue,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Available Game Coins',
                          style: TextStyle(color: pwMuted),
                        ),
                        Text(
                          loading ? 'Loading...' : '$balance coins',
                          style: const TextStyle(
                            color: pwNavy,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '≈ ₹${(balance / 100).toStringAsFixed(2)}  •  1000 coins = ₹10',
                          style: const TextStyle(color: pwMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    methodButton('upi', 'UPI'),
                    const SizedBox(width: 10),
                    methodButton('play_gift_card', 'Google Play'),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final rupees in RedeemPage.amounts)
                      amountCard(rupees, cardWidth),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Only 1 redemption per day. Requests are approved by an admin. '
                  'Coins are deducted when you request and refunded automatically '
                  'if rejected. Only Game Coins can be redeemed; Unlock Coins cannot.',
                  style: TextStyle(color: pwMuted, fontSize: 11),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
