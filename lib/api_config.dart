/// إعدادات RifKoora — مصدر واحد فقط: Worker اللوحة + مسارات 365
/// لا يوجد API-Football هنا.
class AppConfig {
  /// بيانات اللوحة المنشورة (مباريات، دوريات، أخبار، ترتيب...)
  static const String dataUrl =
      'https://rifgoal-proxy.ithran1993.workers.dev/';

  /// نفس الـ Worker لمسارات 365 (today / match / lineups / h2h / stats)
  static const String proxyBaseUrl =
      'https://rifgoal-proxy.ithran1993.workers.dev';

  /// موقع الواجهة / الصور النسبية
  static const String baseUrl = 'https://rifkoora.pages.dev/';

  static const Duration timeout = Duration(seconds: 30);
}

/// توافق خلفي إن بقي في المشروع استيراد باسم ApiConfig
class ApiConfig {
  static const String matchesEndpoint = AppConfig.dataUrl;
  static const String proxyBaseUrl = AppConfig.proxyBaseUrl;
  static const String fallbackEndpoint = AppConfig.dataUrl;
  static const Duration timeout = AppConfig.timeout;

  /// معطّل — الـ Worker يرجع 404. لا تستخدمه.
  @Deprecated('Worker غير متاح — استخدم AppConfig.dataUrl')
  static const String secureApiUrl = '';

  @Deprecated('غير مستخدم')
  static const String appKey = '';
}
