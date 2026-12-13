import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:http/http.dart' as http;

class AdService {
  static bool adsEnabled = false;
  static const String _defaultBannerId =
      'ca-app-pub-3940256099942544/6300978111';
  static const String _defaultInterstitialId =
      'ca-app-pub-3940256099942544/1033173712';

  static String bannerAdUnitId = _defaultBannerId;
  static String interstitialAdUnitId = _defaultInterstitialId;

  static Future<void> init() async {
    try {
      await MobileAds.instance.initialize();
      await fetchRemoteConfig();
    } catch (_) {
      adsEnabled = false;
    }
  }

  static Future<void> fetchRemoteConfig() async {
    try {
      final response = await http
          .get(
            Uri.parse(
              'https://rifgoal-proxy.ithran1993.workers.dev/ads-config',
            ),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) {
        adsEnabled = false;
        return;
      }

      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        adsEnabled = false;
        return;
      }

      final appAds = decoded['app_ads'];
      if (appAds is Map) {
        adsEnabled = appAds['enabled'] == true;

        final remoteBanner = appAds['banner_id']?.toString().trim() ?? '';
        if (remoteBanner.isNotEmpty) {
          bannerAdUnitId = remoteBanner;
        }

        final remoteInterstitial =
            appAds['interstitial_id']?.toString().trim() ?? '';
        if (remoteInterstitial.isNotEmpty) {
          interstitialAdUnitId = remoteInterstitial;
        }
      } else {
        adsEnabled = false;
      }
    } catch (_) {
      adsEnabled = false;
    }
  }
}

class SmartBannerAd extends StatefulWidget {
  const SmartBannerAd({super.key});

  @override
  State<SmartBannerAd> createState() => _SmartBannerAdState();
}

class _SmartBannerAdState extends State<SmartBannerAd> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    if (AdService.adsEnabled) {
      _loadAd();
    }
  }

  void _loadAd() {
    final unitId = AdService.bannerAdUnitId.trim();
    if (unitId.isEmpty) return;

    _bannerAd?.dispose();
    _bannerAd = null;
    _isLoaded = false;

    final ad = BannerAd(
      adUnitId: unitId,
      request: const AdRequest(),
      size: AdSize.banner,
      listener: BannerAdListener(
        onAdLoaded: (loadedAd) {
          if (!mounted) {
            loadedAd.dispose();
            return;
          }
          setState(() {
            _bannerAd = loadedAd as BannerAd;
            _isLoaded = true;
          });
        },
        onAdFailedToLoad: (failedAd, err) {
          failedAd.dispose();
          if (mounted) {
            setState(() {
              _bannerAd = null;
              _isLoaded = false;
            });
          }
        },
      ),
    );

    ad.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    _bannerAd = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AdService.adsEnabled || !_isLoaded || _bannerAd == null) {
      return const SizedBox.shrink();
    }
    return Container(
      alignment: Alignment.center,
      width: _bannerAd!.size.width.toDouble(),
      height: _bannerAd!.size.height.toDouble(),
      child: AdWidget(ad: _bannerAd!),
    );
  }
}
