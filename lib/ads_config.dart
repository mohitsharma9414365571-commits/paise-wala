/// AdMob configuration.
///
/// Development builds use Google's official TEST rewarded ad unit.
/// For release, build with:  --dart-define=USE_REAL_ADS=true
/// (only after your AdMob app review / policy requirements are satisfied).
class AdsConfig {
  static const bool useRealAds = bool.fromEnvironment('USE_REAL_ADS');

  /// Google's official Android test rewarded ad unit.
  static const String testRewardedUnitId =
      'ca-app-pub-3940256099942544/5224354917';

  static const String realRewardedUnitId =
      'ca-app-pub-2655686835423698/9150004693';

  static String get rewardedUnitId =>
      useRealAds ? realRewardedUnitId : testRewardedUnitId;
}
