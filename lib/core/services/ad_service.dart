import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdService {
  static final AdService _instance = AdService._internal();
  factory AdService() => _instance;
  AdService._internal();

  RewardedAd? _rewardedAd;
  bool _isLoadingRewarded = false;

  /// AdMob App ID: ca-app-pub-6789797894626791~3990653767
  /// Rewarded Ad Unit ID: ca-app-pub-6789797894626791/1115304912
  static const String rewardedAdUnitId = 'ca-app-pub-6789797894626791/1115304912';

  /// Banner Ad Unit ID: ca-app-pub-6789797894626791/6363762169
  static const String bannerAdUnitId = 'ca-app-pub-6789797894626791/6363762169';

  /// Standard Google Test Ad Unit IDs (fallback in debug if needed)
  static const String testRewardedAdUnitId = 'ca-app-pub-3940256099942544/5224354917';
  static const String testBannerAdUnitId = 'ca-app-pub-3940256099942544/6300978111';

  Future<void> initialize() async {
    try {
      await MobileAds.instance.initialize();
      loadRewardedAd();
    } catch (e) {
      debugPrint('AdMob initialization error: $e');
    }
  }

  void loadRewardedAd() {
    if (_isLoadingRewarded || _rewardedAd != null) return;
    _isLoadingRewarded = true;

    final String adUnitId = kDebugMode ? testRewardedAdUnitId : rewardedAdUnitId;

    RewardedAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (RewardedAd ad) {
          _rewardedAd = ad;
          _isLoadingRewarded = false;
          debugPrint('Rewarded ad loaded successfully.');
        },
        onAdFailedToLoad: (LoadAdError error) {
          _rewardedAd = null;
          _isLoadingRewarded = false;
          debugPrint('RewardedAd failed to load: $error');
          // If real ad failed in release/test, retry with test unit in debug
          if (adUnitId != testRewardedAdUnitId && kDebugMode) {
            RewardedAd.load(
              adUnitId: testRewardedAdUnitId,
              request: const AdRequest(),
              rewardedAdLoadCallback: RewardedAdLoadCallback(
                onAdLoaded: (ad) {
                  _rewardedAd = ad;
                },
                onAdFailedToLoad: (err) {
                  _rewardedAd = null;
                },
              ),
            );
          }
        },
      ),
    );
  }

  /// Shows the rewarded ad if available and calls onUserEarnedReward.
  Future<bool> showRewardedAd({
    required VoidCallback onUserEarnedReward,
    VoidCallback? onAdDismissed,
    Function(String error)? onAdFailedToShow,
  }) async {
    if (_rewardedAd == null) {
      loadRewardedAd();
      onAdFailedToShow?.call('Ad is still loading. Please try again in a moment.');
      return false;
    }

    bool userEarnedReward = false;

    _rewardedAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (RewardedAd ad) {
        debugPrint('Rewarded ad showed full screen.');
      },
      onAdDismissedFullScreenContent: (RewardedAd ad) {
        ad.dispose();
        _rewardedAd = null;
        loadRewardedAd(); // Preload next ad
        onAdDismissed?.call();
        if (userEarnedReward) {
          onUserEarnedReward();
        }
      },
      onAdFailedToShowFullScreenContent: (RewardedAd ad, AdError error) {
        ad.dispose();
        _rewardedAd = null;
        loadRewardedAd();
        onAdFailedToShow?.call(error.message);
      },
    );

    await _rewardedAd!.show(
      onUserEarnedReward: (AdWithoutView ad, RewardItem reward) {
        userEarnedReward = true;
        debugPrint('User earned reward: ${reward.amount} ${reward.type}');
      },
    );

    return true;
  }
}
