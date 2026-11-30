import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';
import '../ads_config.dart';
import '../main.dart' show pwBlue, pwNavy, pwMuted, pwGreen, pwPaleBlue;
import '../services/paise_wala_service.dart';

enum _AdState { loading, ready, failed, showing, verifying }

/// Rewarded ad page. The app NEVER credits coins itself: the Unlock Coin is
/// granted by the server after Google's server-side verification (SSV)
/// callback reaches the `admob-ssv` Edge Function. The app only re-reads the
/// balance from Supabase.
class WatchAdPage extends StatefulWidget {
  const WatchAdPage({super.key});

  @override
  State<WatchAdPage> createState() => _WatchAdPageState();
}

class _WatchAdPageState extends State<WatchAdPage> {
  final service = PaiseWalaService.instance;
  RewardedAd? _ad;
  _AdState _state = _AdState.loading;
  String? _message;
  int _unlockBalance = 0;
  bool _earned = false;

  @override
  void initState() {
    super.initState();
    _loadBalance();
    _loadAd();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  Future<int?> _fetchBalance() async {
    try {
      final w = await service.getWallet();
      return (w?['unlock_balance'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadBalance() async {
    final b = await _fetchBalance();
    if (!mounted || b == null) return;
    setState(() => _unlockBalance = b);
  }

  void _loadAd() {
    setState(() {
      _state = _AdState.loading;
    });
    RewardedAd.load(
      adUnitId: AdsConfig.rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _ad = ad;
            _state = _AdState.ready;
          });
        },
        onAdFailedToLoad: (error) {
          if (!mounted) return;
          setState(() {
            _ad = null;
            _state = _AdState.failed;
            _message = error.code == 3
                ? 'No ad available right now. Please try again later.'
                : 'Could not load an ad (${error.message}).';
          });
        },
      ),
    );
  }

  void _showAd() {
    final ad = _ad;
    final user = service.currentUser;
    if (ad == null || user == null || _state != _AdState.ready) return;
    _ad = null;
    _earned = false;
    final before = _unlockBalance;

    ad.setServerSideOptions(ServerSideVerificationOptions(userId: user.id));
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _onDismissed(before);
      },
      onAdFailedToShowFullScreenContent: (a, error) {
        a.dispose();
        if (!mounted) return;
        setState(() {
          _state = _AdState.failed;
          _message = 'The ad could not be shown. Please try again.';
        });
      },
    );
    setState(() {
      _state = _AdState.showing;
      _message = null;
    });
    ad.show(onUserEarnedReward: (view, reward) {
      // Only a flag. Never add coins here.
      _earned = true;
    });
  }

  Future<void> _onDismissed(int before) async {
    if (!mounted) return;
    if (!_earned) {
      setState(() => _message = 'Ad closed early. No coin earned.');
      _loadAd();
      return;
    }
    setState(() {
      _state = _AdState.verifying;
      _message = 'Verifying your reward...';
    });
    // Wait for the server (SSV) to credit the coin.
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final b = await _fetchBalance();
      if (!mounted) return;
      if (b != null && b > before) {
        setState(() {
          _unlockBalance = b;
          _message = '+1 Unlock Coin added!';
        });
        _loadAd();
        return;
      }
    }
    if (!mounted) return;
    setState(() => _message =
        'Reward is still being verified. It will appear in your wallet shortly.');
    _loadAd();
  }

  @override
  Widget build(BuildContext context) {
    final busy = _state == _AdState.loading ||
        _state == _AdState.showing ||
        _state == _AdState.verifying;
    final ready = _state == _AdState.ready;
    return Scaffold(
      appBar: AppBar(title: const Text('Watch Ad')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            color: pwPaleBlue,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  const Icon(Icons.play_circle_fill, size: 56, color: pwBlue),
                  const SizedBox(height: 8),
                  const Text('Your Unlock Coins',
                      style: TextStyle(color: pwMuted)),
                  Text('$_unlockBalance',
                      style: const TextStyle(
                          color: pwNavy,
                          fontSize: 34,
                          fontWeight: FontWeight.w900)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Watch a full ad to earn 1 Unlock Coin.',
              style: TextStyle(color: pwNavy, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text(
            '1 Unlock Coin unlocks 1 game. Unlock Coins cannot be withdrawn, transferred, or converted to cash or gift cards.',
            style: TextStyle(color: pwMuted, fontSize: 12),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: ready ? _showAd : null,
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.ondemand_video),
            label: Text(switch (_state) {
              _AdState.loading => 'Loading ad...',
              _AdState.ready => 'Watch ad',
              _AdState.failed => 'Ad unavailable',
              _AdState.showing => 'Ad playing...',
              _AdState.verifying => 'Verifying reward...',
            }),
          ),
          if (_state == _AdState.failed) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _loadAd, child: const Text('Retry')),
          ],
          if (_message != null) ...[
            const SizedBox(height: 14),
            Text(_message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: _message!.startsWith('+') ? pwGreen : pwMuted,
                    fontWeight: FontWeight.w700)),
          ],
        ],
      ),
    );
  }
}
