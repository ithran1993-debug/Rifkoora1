import 'package:flutter/material.dart';

/// إعدادات RifKoora — مصدر واحد: Worker اللوحة + مسارات 365
class AppConfig {
  /// بيانات اللوحة المنشورة
  static const String dataUrl =
      'https://rifgoal-proxy.ithran1993.workers.dev/';

  /// مسارات 365 على نفس الـ Worker
  static const String proxyBaseUrl =
      'https://rifgoal-proxy.ithran1993.workers.dev';

  static const String baseUrl = 'https://rifkoora.pages.dev/';

  static const Duration timeout = Duration(seconds: 30);

  // —— ألوان الواجهة ——
  static const Color pageBg = Color(0xFFF5F7FA);
  static const Color borderColor = Color(0xFFE2E8F0);
  static const Color textDark = Color(0xFF0F172A);
  static const Color textMuted = Color(0xFF64748B);
  static const Color primary = Color(0xFF1D4ED8);
  static const Color accent = Color(0xFF0A84FF);

  /// رؤوس صور الشبكة
  static const Map<String, String> imageHeaders = {
    'User-Agent': 'Mozilla/5.0 (compatible; RifKoora/1.0)',
    'Accept': 'image/webp,image/apng,image/*,*/*;q=0.8',
  };
}

/// توافق خلفي
class ApiConfig {
  static const String matchesEndpoint = AppConfig.dataUrl;
  static const String proxyBaseUrl = AppConfig.proxyBaseUrl;
  static const String fallbackEndpoint = AppConfig.dataUrl;
  static const Duration timeout = AppConfig.timeout;

  @Deprecated('غير متاح')
  static const String secureApiUrl = '';

  @Deprecated('غير مستخدم')
  static const String appKey = '';
}
