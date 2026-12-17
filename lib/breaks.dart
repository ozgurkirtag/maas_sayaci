part of 'main.dart';

InterstitialAd? _transition;
bool _loadingBreak = false;
DateTime _lastAd = DateTime.now(), _loaded = DateTime.now();
int _visits = 0;
void resetBreak() {
  _transition?.dispose();
  _transition = null;
  _lastAd = DateTime.now();
  _visits = 0;
}

void preloadBreak() {
  if (!adsAllowed.value || _transition != null || _loadingBreak) return;
  final gen = _consentGeneration;
  _loadingBreak = true;
  InterstitialAd.load(
      adUnitId: 'ca-app-pub-7094485651472008/4524662696',
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(onAdLoaded: (a) {
        _loadingBreak = false;
        if (gen != _consentGeneration || !adsAllowed.value) {
          a.dispose();
          return;
        }
        _loaded = DateTime.now();
        _transition = a;
      }, onAdFailedToLoad: (_) {
        _loadingBreak = false;
      }));
}

void onBreak(DateTime start) {
  if (!adsAllowed.value ||
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
    return;
  final now = DateTime.now();
  if (now.difference(start).inSeconds < 8) return;
  _visits++;
  if (now.difference(_loaded).inMinutes >= 50) {
    _transition?.dispose();
    _transition = null;
  }
  final a = _transition;
  if (a == null) {
    preloadBreak();
    return;
  }
  if (_visits < 3 || now.difference(_lastAd).inSeconds < 150) return;
  _transition = null;
  _lastAd = now;
  _visits = 0;
  void done(InterstitialAd ad) {
    ad.dispose();
    preloadBreak();
  }

  a.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: done,
      onAdFailedToShowFullScreenContent: (a, _) => done(a));
  a.show();
}

class BudgetAd extends StatelessWidget {
  const BudgetAd({super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, b) {
        if (b.maxWidth < 320 ||
            MediaQuery.viewInsetsOf(c).bottom > 0 ||
            ModalRoute.of(c)?.isCurrent != true) return const SizedBox.shrink();
        return const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Center(child: BannerAdBox()));
      });
}
