import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:paise_wala/main.dart';
import 'package:paise_wala/pages/daily_bonus_page.dart';
import 'package:paise_wala/pages/wallet_widgets.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-publishable-key',
    );
  });

  testWidgets('Home shows required quick actions and no Earn/Offers',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: MainShell()),
    );

    expect(find.text('Paise Wala'), findsOneWidget);
    expect(find.text('Quick actions'), findsOneWidget);
    for (final label in [
      'Daily Bonus',
      'Tasks',
      'Watch Ad',
      'Games',
      'Surveys',
      'Refer & Earn',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Offers'), findsNothing);
    // The Earn bottom-navigation tab is gone.
    expect(find.text('Earn'), findsNothing);
  });

  testWidgets('bottom navigation opens wallet screen', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: MainShell()),
    );

    await tester.tap(find.text('Wallet').last);
    await tester.pump();

    expect(find.text('Your rewards wallet'), findsOneWidget);
  });

  testWidgets('wallet shows two separate balances', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WalletBalanceCards(gameCoins: 250, unlockCoins: 3),
        ),
      ),
    );

    expect(find.text('Game Coins (withdrawable)'), findsOneWidget);
    expect(find.text('250 coins'), findsOneWidget);
    expect(find.textContaining('100 coins = ₹1'), findsOneWidget);
    expect(find.text('Unlock Coins'), findsOneWidget);
    expect(find.text('3 coins'), findsOneWidget);
    expect(find.textContaining('Cannot be withdrawn'), findsOneWidget);
  });

  testWidgets('daily bonus strip shows claimed, today and upcoming days',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DailyStreakStrip(
              rewards: [5, 10, 20, 25, 30, 40, 50],
              claimedUpto: 2,
              currentDay: 3,
              claimedToday: false,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Claimed'), findsNWidgets(2));
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Upcoming'), findsNWidgets(4));
    expect(find.text('20 coins'), findsOneWidget);
    expect(find.text('50 coins'), findsOneWidget);
  });
}
