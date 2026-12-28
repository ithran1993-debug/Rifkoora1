import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'ad_service.dart';
import 'api_service.dart';
import 'app_config.dart';
import 'match_details_page.dart';

typedef _JsonMap = Map<String, dynamic>;

bool _isJsonMap(dynamic value) =>
    value is _JsonMap || value is Map<dynamic, dynamic>;

_JsonMap _toJsonMap(dynamic value) {
  if (value is _JsonMap) return value;
  if (value is Map<dynamic, dynamic>) {
    final result = <String, dynamic>{};
    value.forEach((k, v) => result[k.toString()] = v);
    return result;
  }
  return <String, dynamic>{};
}

List<dynamic> _toJsonList(dynamic value) {
  if (value is List<dynamic>) return value;
  return const <dynamic>[];
}

int _parseOrder(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 99;
}

class RifKooraPalette {
  static const canvasDark = Color(0xFF0A0E17);
  static const surfaceDark = Color(0xFF151B28);
  static const surfaceElevated = Color(0xFF1C2436);
  static const borderDark = Color(0xFF2A3347);
  static const accentBlue = Color(0xFF3B82F6);
  static const accentBlueSoft = Color(0xFF2563EB);
  static const gold = Color(0xFFFBBF24);
  static const liveGreen = Color(0xFF16A34A);
  static const textMuted = Color(0xFF94A3B8);
}

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
    };

    try {
      await AdService.init();
    } catch (_) {}

    runApp(const RifGoalApp());
  }, (Object error, StackTrace stackTrace) {});
}

class RifGoalApp extends StatefulWidget {
  const RifGoalApp({super.key});

  @override
  State<RifGoalApp> createState() => _RifGoalAppState();
}

class _RifGoalAppState extends State<RifGoalApp> {
  bool _isDark = true;

  void _toggleTheme(bool val) {
    setState(() => _isDark = val);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RifKoora',
      debugShowCheckedModeBanner: false,
      theme: _isDark
          ? ThemeData.dark().copyWith(
              scaffoldBackgroundColor: RifKooraPalette.canvasDark,
              primaryColor: RifKooraPalette.accentBlue,
              cardColor: RifKooraPalette.surfaceDark,
              colorScheme: const ColorScheme.dark(
                primary: RifKooraPalette.accentBlue,
                secondary: RifKooraPalette.gold,
                surface: RifKooraPalette.surfaceDark,
              ),
              appBarTheme: const AppBarTheme(
                backgroundColor: RifKooraPalette.canvasDark,
                elevation: 0,
                centerTitle: false,
              ),
            )
          : ThemeData.light().copyWith(
              scaffoldBackgroundColor: AppConfig.pageBg,
              primaryColor: RifKooraPalette.accentBlue,
              cardColor: Colors.white,
              appBarTheme: const AppBarTheme(
                backgroundColor: Colors.white,
                foregroundColor: AppConfig.textDark,
                elevation: 0.5,
                centerTitle: false,
              ),
            ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: MainHomeScreen(
        isDark: _isDark,
        onThemeChanged: _toggleTheme,
      ),
    );
  }
}

class MainHomeScreen extends StatefulWidget {
  final bool isDark;
  final ValueChanged<bool> onThemeChanged;

  const MainHomeScreen({
    super.key,
    required this.isDark,
    required this.onThemeChanged,
  });

  @override
  State<MainHomeScreen> createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends State<MainHomeScreen> {
  int _currentIndex = 0;
  bool _isLoading = true;
  String? _errorMsg;
  Timer? _autoRefreshTimer;
  Timer? _secondTickTimer;
  Timer? _liveDetailsTimer;

  _JsonMap _settings = <String, dynamic>{
    'siteTitle': 'RifKoora',
    'announcement': '',
  };
  List<dynamic> _leagues = const [];
  List<dynamic> _matches = const [];
  _JsonMap _standings = <String, dynamic>{};
  _JsonMap _topScorers = <String, dynamic>{};
  List<dynamic> _news = const [];
  final Map<String, List<dynamic>> _localNewsComments = {};

  late String _selectedLocalDate;
  late String _lastTodayIso;
  bool _liveOnly = false;
  String? _selectedLeagueFilter;
  String? _selectedStandingLeague;
  String? _selectedScorerLeague;
  String _selectedNewsChip = 'الكل';

  Color get _bg =>
      widget.isDark ? RifKooraPalette.canvasDark : AppConfig.pageBg;
  Color get _card =>
      widget.isDark ? RifKooraPalette.surfaceDark : Colors.white;
  Color get _cardAlt =>
      widget.isDark ? RifKooraPalette.surfaceElevated : const Color(0xFFF1F5F9);
  Color get _border =>
      widget.isDark ? RifKooraPalette.borderDark : AppConfig.borderColor;
  Color get _textMain => widget.isDark ? Colors.white : AppConfig.textDark;

  @override
  void initState() {
    super.initState();
    _lastTodayIso = ApiService.toLocalIsoDate(DateTime.now());
    _selectedLocalDate = _lastTodayIso;
    _loadData();

    _autoRefreshTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _loadData(silent: true),
    );
    _secondTickTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onSecondTick(),
    );
    _liveDetailsTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) async {
        if (!mounted || _matches.isEmpty) return;
        try {
          final changed = await ApiService.pollLiveMatchesFrom365(
            _matches,
            ApiService.toLocalIsoDate(DateTime.now()),
          );
          if (changed && mounted) setState(() {});
        } catch (_) {}
      },
    );
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _secondTickTimer?.cancel();
    _liveDetailsTimer?.cancel();
    super.dispose();
  }

  void _onSecondTick() {
    if (!mounted) return;
    final todayIso = ApiService.toLocalIsoDate(DateTime.now());
    bool needsRebuild = false;

    if (todayIso != _lastTodayIso) {
      _lastTodayIso = todayIso;
      _selectedLocalDate = todayIso;
      needsRebuild = true;
    }

    for (final item in _matches) {
      if (!_isJsonMap(item)) continue;
      final m = _toJsonMap(item);
      if (ApiService.isMatchLive(m)) {
        final currentStatus = (m['status'] ?? 'NS').toString().toUpperCase();
        if (currentStatus == 'NS') {
          m['status'] = 'LIVE';
          m['scoreHome'] ??= 0;
          m['scoreAway'] ??= 0;
        }
        needsRebuild = true;
      }
    }

    if (needsRebuild) setState(() {});
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMsg = null;
      });
    }

    try {
      final decoded = await ApiService.fetchAppData();
      if (!mounted) return;
      final data = _toJsonMap(decoded);

      final parsedStandings = <String, dynamic>{};
      if (_isJsonMap(data['standings'])) {
        _toJsonMap(data['standings']).forEach((k, v) {
          parsedStandings[k.toString()] = v;
        });
      }

      final parsedScorers = <String, dynamic>{};
      if (_isJsonMap(data['topScorers'])) {
        _toJsonMap(data['topScorers']).forEach((k, v) {
          parsedScorers[k.toString()] = v;
        });
      }

      setState(() {
        if (_isJsonMap(data['settings'])) {
          _settings = _toJsonMap(data['settings']);
        }
        _leagues = _toJsonList(data['leagues']);
        _matches = _toJsonList(data['matches']);
        _standings = parsedStandings;
        _topScorers = parsedScorers;
        _news = _toJsonList(data['news']);

        if (_standings.isNotEmpty &&
            (_selectedStandingLeague == null ||
                !_standings.containsKey(_selectedStandingLeague))) {
          _selectedStandingLeague = _standings.keys.first;
        }
        if (_topScorers.isNotEmpty &&
            (_selectedScorerLeague == null ||
                !_topScorers.containsKey(_selectedScorerLeague))) {
          _selectedScorerLeague = _topScorers.keys.first;
        }
        _isLoading = false;
      });

      if (_matches.isNotEmpty) {
        try {
          final changed = await ApiService.pollLiveMatchesFrom365(
            _matches,
            ApiService.toLocalIsoDate(DateTime.now()),
          );
          if (changed && mounted) setState(() {});
        } catch (_) {}
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (!silent) {
          _errorMsg = 'تعذر تحديث البيانات، اسحب للأسفل للمحاولة مجدداً.';
        }
      });
    }
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final opened =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح الرابط حالياً')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح الرابط حالياً')),
        );
      }
    }
  }

  void _openSettingsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) => Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: RifKooraPalette.gold.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Text(
                  'إعدادات RifKoora',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: _textMain,
                  ),
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  activeThumbColor: RifKooraPalette.accentBlue,
                  secondary: const Icon(Icons.dark_mode,
                      color: RifKooraPalette.gold),
                  title: const Text('الوضع الليلي الداكن',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  value: widget.isDark,
                  onChanged: (val) {
                    widget.onThemeChanged(val);
                    setSheetState(() {});
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.refresh,
                      color: RifKooraPalette.accentBlue),
                  title: const Text('تحديث النتائج والبيانات الآن',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _loadData();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.mail_outline,
                      color: RifKooraPalette.accentBlue),
                  title: const Text('تواصل معنا',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle:
                      const Text('https://rifkoora.pages.dev/contact.html'),
                  onTap: () => _openUrl(
                    ctx,
                    'https://rifkoora.pages.dev/contact.html',
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined,
                      color: RifKooraPalette.accentBlue),
                  title: const Text('سياسة الخصوصية',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle:
                      const Text('https://rifkoora.pages.dev/privacy.html'),
                  onTap: () => _openUrl(
                    ctx,
                    'https://rifkoora.pages.dev/privacy.html',
                  ),
                ),
                const ListTile(
                  leading: Icon(Icons.info_outline,
                      color: RifKooraPalette.textMuted),
                  title: Text('إصدار التطبيق'),
                  trailing: Text('RifKoora Pro',
                      style: TextStyle(color: RifKooraPalette.gold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAppLogoBadge() {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: RifKooraPalette.gold.withValues(alpha: 0.65)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Image.asset(
          'assets/fonts/icon.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Image.network(
            'https://rifkoora.pages.dev/icon.png',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              color: RifKooraPalette.accentBlue,
              child: const Icon(Icons.sports_soccer,
                  color: Colors.white, size: 19),
            ),
          ),
        ),
      ),
    );
  }

  String _screenHeaderTitle() {
    switch (_currentIndex) {
      case 0:
        return 'المباريات';
      case 1:
        return 'الترتيب';
      case 2:
        return 'البطولات';
      case 3:
        return 'الهدافين';
      case 4:
        return 'الأخبار';
      default:
        return 'RifKoora';
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _settings['siteTitle']?.toString().isNotEmpty == true
        ? _settings['siteTitle'].toString()
        : 'RifKoora';
    final announcement = _settings['announcement']?.toString() ?? '';

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        title: Row(
          children: [
            _buildAppLogoBadge(),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _screenHeaderTitle(),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: _textMain,
                  ),
                ),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    color: RifKooraPalette.gold,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.more_vert, color: RifKooraPalette.textMuted),
            tooltip: 'الإعدادات',
            onPressed: _openSettingsSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          if (announcement.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    RifKooraPalette.accentBlueSoft,
                    RifKooraPalette.accentBlue,
                  ],
                ),
              ),
              child: Text(
                announcement,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: Colors.white,
                ),
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: RifKooraPalette.accentBlue,
                    ),
                  )
                : _errorMsg != null && _matches.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _errorMsg!,
                              style: const TextStyle(
                                  color: RifKooraPalette.textMuted),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: RifKooraPalette.accentBlue,
                              ),
                              onPressed: () => _loadData(),
                              child: const Text('إعادة المحاولة'),
                            ),
                          ],
                        ),
                      )
                    : IndexedStack(
                        index: _currentIndex,
                        children: [
                          _buildMatchesTab(),
                          _buildStandingsTab(),
                          _buildLeaguesTab(),
                          _buildScorersTab(),
                          _buildNewsTab(),
                        ],
                      ),
          ),
          const SmartBannerAd(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: _bg,
          border: Border(top: BorderSide(color: _border, width: 0.7)),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          type: BottomNavigationBarType.fixed,
          backgroundColor: _bg,
          selectedItemColor: RifKooraPalette.accentBlue,
          unselectedItemColor: RifKooraPalette.textMuted,
          selectedLabelStyle:
              const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
          unselectedLabelStyle: const TextStyle(fontSize: 10.5),
          onTap: (idx) => setState(() => _currentIndex = idx),
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.sports_soccer_outlined),
              activeIcon: Icon(Icons.sports_soccer),
              label: 'المباريات',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.format_list_numbered_rtl_outlined),
              activeIcon: Icon(Icons.format_list_numbered_rtl),
              label: 'الترتيب',
            ),
            BottomNavigationBarItem(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _currentIndex == 2
                      ? RifKooraPalette.accentBlue
                      : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.emoji_events_rounded,
                  size: 20,
                  color: _currentIndex == 2
                      ? Colors.white
                      : RifKooraPalette.textMuted,
                ),
              ),
              label: 'البطولات',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.star_outline),
              activeIcon: Icon(Icons.star),
              label: 'الهدافين',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.article_outlined),
              activeIcon: Icon(Icons.article),
              label: 'الأخبار',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeaguesHorizontalBar({
    required List<String> leagueNames,
    required String? selectedLeague,
    required ValueChanged<String> onSelect,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: leagueNames.map((name) {
          final isSelected = name == selectedLeague;
          return Padding(
            padding: const EdgeInsets.only(left: 8),
            child: GestureDetector(
              onTap: () => onSelect(name),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? RifKooraPalette.accentBlue : _card,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected ? RifKooraPalette.accentBlue : _border,
                  ),
                ),
                child: Text(
                  name,
                  style: TextStyle(
                    color: isSelected ? Colors.white : RifKooraPalette.textMuted,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Map<String, String> _leagueLogosMap() {
    final logos = <String, String>{};
    for (final rawLeague in _leagues) {
      if (!_isJsonMap(rawLeague)) continue;
      final l = _toJsonMap(rawLeague);
      final name = l['name']?.toString() ?? '';
      final logo = l['logo']?.toString() ?? '';
      if (name.isNotEmpty && logo.isNotEmpty) {
        logos[name] = logo;
      }
    }
    return logos;
  }

  Map<String, int> _leagueOrderMap() {
    final order = <String, int>{};
    for (final rawLeague in _leagues) {
      if (!_isJsonMap(rawLeague)) continue;
      final l = _toJsonMap(rawLeague);
      final name = l['name']?.toString() ?? '';
      if (name.isNotEmpty) {
        order[name] = _parseOrder(l['order']);
      }
    }
    return order;
  }

  bool _isMatchFinished(_JsonMap m, {required bool isLive}) {
    if (isLive) return false;
    final rawStatus = (m['status'] ?? m['statusShort'] ?? m['state'] ?? '')
        .toString()
        .trim()
        .toUpperCase();

    const finishedCodes = {
      'FT',
      'AET',
      'PEN',
      'FINISHED',
      'COMPLETE',
      'COMPLETED',
      'FINAL',
      'CLOSED',
      'ENDED',
      'انتهت',
      'انتهى',
    };
    if (finishedCodes.contains(rawStatus)) return true;

    const nonFinishedCodes = {
      'NS',
      'TBD',
      'PST',
      'POSTPONED',
      'CANC',
      'CANCELLED',
      'SUSP',
      'SUSPENDED',
      'ABD',
      'ABANDONED',
      'DELAYED',
      'لم تبدأ',
    };
    if (nonFinishedCodes.contains(rawStatus)) return false;

    final matchDate = ApiService.getLocalMatchDate(m, _selectedLocalDate);
    final todayIso = ApiService.toLocalIsoDate(DateTime.now());
    final hasValidScore = m['scoreHome'] != null && m['scoreAway'] != null;
    if (hasValidScore && matchDate.isNotEmpty && matchDate.compareTo(todayIso) < 0) {
      return true;
    }
    return false;
  }

  Widget _buildMatchesTab() {
    final liveMatches = _matches.where((rawMatch) {
      if (!_isJsonMap(rawMatch)) return false;
      return ApiService.isMatchLive(_toJsonMap(rawMatch));
    }).toList();

    final dateFiltered = _liveOnly
        ? liveMatches
        : _matches.where((rawMatch) {
            if (!_isJsonMap(rawMatch)) return false;
            final m = _toJsonMap(rawMatch);
            return ApiService.getLocalMatchDate(m, _selectedLocalDate) ==
                _selectedLocalDate;
          }).toList();

    final displayedMatches = _selectedLeagueFilter == null
        ? dateFiltered
        : dateFiltered.where((rawMatch) {
            if (!_isJsonMap(rawMatch)) return false;
            return _toJsonMap(rawMatch)['league']?.toString() ==
                _selectedLeagueFilter;
          }).toList();

    final leagueNames = <String>{
      for (final rawLeague in _leagues)
        if (_isJsonMap(rawLeague) && _toJsonMap(rawLeague)['name'] != null)
          _toJsonMap(rawLeague)['name'].toString(),
      for (final rawMatch in _matches)
        if (_isJsonMap(rawMatch) && _toJsonMap(rawMatch)['league'] != null)
          _toJsonMap(rawMatch)['league'].toString(),
    }.toList();

    final grouped = <String, List<_JsonMap>>{};
    for (final rawMatch in displayedMatches) {
      if (!_isJsonMap(rawMatch)) continue;
      final m = _toJsonMap(rawMatch);
      final league = (m['league']?.toString().trim().isNotEmpty == true)
          ? m['league'].toString().trim()
          : 'بطولات أخرى';
      grouped.putIfAbsent(league, () => <_JsonMap>[]).add(m);
    }

    final orderMap = _leagueOrderMap();
    final logosMap = _leagueLogosMap();
    final sortedLeagues = grouped.keys.toList()
      ..sort((a, b) => (orderMap[a] ?? 99).compareTo(orderMap[b] ?? 99));

    return RefreshIndicator(
      color: RifKooraPalette.accentBlue,
      onRefresh: () => _loadData(),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        children: [
          _buildWeekDaysStrip(),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'مباريات اليوم',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: _textMain,
                ),
              ),
              Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _liveOnly = !_liveOnly),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: _liveOnly
                            ? RifKooraPalette.gold.withValues(alpha: 0.18)
                            : _card,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _liveOnly ? RifKooraPalette.gold : _border,
                        ),
                      ),
                      child: Text(
                        'مباشر (${liveMatches.length})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _liveOnly
                              ? RifKooraPalette.gold
                              : RifKooraPalette.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => setState(() => _selectedLeagueFilter = null),
                    child: const Text(
                      'الكل',
                      style: TextStyle(
                        fontSize: 12,
                        color: RifKooraPalette.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (leagueNames.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: leagueNames.take(8).map((lg) {
                  final active = _selectedLeagueFilter == lg;
                  return Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _selectedLeagueFilter = active ? null : lg;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: active ? RifKooraPalette.accentBlue : _card,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color:
                                active ? RifKooraPalette.accentBlue : _border,
                          ),
                        ),
                        child: Text(
                          lg,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: active
                                ? Colors.white
                                : RifKooraPalette.textMuted,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 16),
          if (sortedLeagues.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _border),
              ),
              child: const Center(
                child: Text(
                  'لا توجد مباريات مجدولة في هذا اليوم.',
                  style: TextStyle(color: RifKooraPalette.textMuted),
                ),
              ),
            )
          else
            ...sortedLeagues.map(
              (league) => _buildLeagueGroupCard(
                league: league,
                logoUrl: logosMap[league],
                matches: grouped[league] ?? const <_JsonMap>[],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLeagueGroupCard({
    required String league,
    required String? logoUrl,
    required List<_JsonMap> matches,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: _cardAlt,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                if (logoUrl != null && logoUrl.isNotEmpty) ...[
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Image.network(
                      logoUrl,
                      fit: BoxFit.contain,
                      headers: AppConfig.imageHeaders,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.emoji_events,
                        size: 18,
                        color: RifKooraPalette.gold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ] else ...[
                  const Icon(
                    Icons.emoji_events,
                    size: 18,
                    color: RifKooraPalette.gold,
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    league,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _textMain,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                Text(
                  '${matches.length}',
                  style: const TextStyle(
                    color: RifKooraPalette.gold,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          ...matches.asMap().entries.map((entry) {
            final idx = entry.key;
            final m = entry.value;
            final isLast = idx == matches.length - 1;
            return _buildMatchRowTile(m, showDivider: !isLast);
          }),
        ],
      ),
    );
  }

  Widget _buildMatchRowTile(_JsonMap m, {required bool showDivider}) {
    final isLive = ApiService.isMatchLive(m);
    final isFinished = _isMatchFinished(m, isLive: isLive);
    final localTime = ApiService.getLocalMatchTime(m);
    final league = m['league']?.toString() ?? 'كرة القدم';
    final minStr = ApiService.computeLiveMinute(m);

    final homeScore = m['scoreHome']?.toString() ?? '0';
    final awayScore = m['scoreAway']?.toString() ?? '0';
    final showScore = isLive || isFinished;

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MatchDetailsPage(
              match: m,
              isDark: widget.isDark,
              isLive: isLive,
              liveMinute: minStr,
              localTime: localTime,
              leagueStandings: _toJsonList(_standings[league]),
              onLoadDetails: () => ApiService.fetchSingleMatchDetails(m),
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: isLive
              ? RifKooraPalette.gold.withValues(alpha: 0.04)
              : Colors.transparent,
          border: showDivider
              ? Border(bottom: BorderSide(color: _border, width: 0.7))
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      m['home']?.toString() ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: _textMain,
                        height: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _teamLogo(m['homeLogo']?.toString(), size: 34),
                ],
              ),
            ),
            SizedBox(
              width: 84,
              child: Column(
                children: [
                  Text(
                    showScore ? '$homeScore - $awayScore' : localTime,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: showScore ? 16 : 14,
                      color: isLive ? RifKooraPalette.gold : _textMain,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (isLive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: RifKooraPalette.gold,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        minStr.isNotEmpty ? minStr : 'مباشر',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  else if (isFinished)
                    const Text(
                      'انتهت',
                      style: TextStyle(
                        fontSize: 11,
                        color: RifKooraPalette.liveGreen,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  else
                    const Text(
                      'لم تبدأ',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: RifKooraPalette.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  _teamLogo(m['awayLogo']?.toString(), size: 34),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      m['away']?.toString() ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: _textMain,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeekDaysStrip() {
    const daysAr = [
      'إثنين',
      'ثلاثاء',
      'أربعاء',
      'خميس',
      'جمعة',
      'سبت',
      'أحد',
    ];
    final today = DateTime.now();

    return SizedBox(
      height: 68,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: 7,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final offset = index - 2;
          final date = DateTime(today.year, today.month, today.day)
              .add(Duration(days: offset));
          final iso = ApiService.toLocalIsoDate(date);
          final isSelected = !_liveOnly && iso == _selectedLocalDate;

          return GestureDetector(
            onTap: () => setState(() {
              _selectedLocalDate = iso;
              _liveOnly = false;
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 58,
              decoration: BoxDecoration(
                color: isSelected
                    ? RifKooraPalette.accentBlue
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    daysAr[date.weekday - 1],
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? Colors.white
                          : RifKooraPalette.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${date.day}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: isSelected ? Colors.white : _textMain,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _teamLogo(String? url, {double size = 42}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.06),
      ),
      child: (url == null || url.isEmpty)
          ? Icon(Icons.shield, size: size * 0.6, color: RifKooraPalette.textMuted)
          : ClipOval(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                headers: AppConfig.imageHeaders,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.shield,
                  size: size * 0.6,
                  color: RifKooraPalette.textMuted,
                ),
              ),
            ),
    );
  }

  Widget _buildStandingsTab() {
    final leagueNames = _standings.keys.toList();
    if (leagueNames.isEmpty) {
      return const Center(
        child: Text(
          'لا تتوفر جداول الترتيب حالياً.',
          style: TextStyle(color: RifKooraPalette.textMuted),
        ),
      );
    }

    final activeLeague = (_selectedStandingLeague != null &&
            _standings.containsKey(_selectedStandingLeague))
        ? _selectedStandingLeague!
        : leagueNames.first;
    final rows = _toJsonList(_standings[activeLeague]);

    return RefreshIndicator(
      color: RifKooraPalette.accentBlue,
      onRefresh: () => _loadData(),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Text(
            activeLeague,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: _textMain,
            ),
          ),
          const SizedBox(height: 12),
          _buildLeaguesHorizontalBar(
            leagueNames: leagueNames,
            selectedLeague: activeLeague,
            onSelect: (name) => setState(() => _selectedStandingLeague = name),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Container(
                  color: _cardAlt,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  child: const Row(
                    children: [
                      Expanded(
                        flex: 6,
                        child: Text(
                          'الفريق',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: RifKooraPalette.textMuted,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 30,
                        child: Text('لعب',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: RifKooraPalette.textMuted)),
                      ),
                      SizedBox(
                        width: 48,
                        child: Text('له/عليه',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: RifKooraPalette.textMuted)),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text('نقاط',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: RifKooraPalette.gold)),
                      ),
                    ],
                  ),
                ),
                ...rows.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final rawItem = entry.value;
                  if (!_isJsonMap(rawItem)) return const SizedBox.shrink();
                  final item = _toJsonMap(rawItem);
                  final rank = _parseOrder(item['rank'] ?? (idx + 1));
                  final isLast = idx == rows.length - 1;

                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                    decoration: BoxDecoration(
                      border: isLast
                          ? null
                          : Border(
                              bottom:
                                  BorderSide(color: _border, width: 0.6)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 22,
                          child: Text(
                            '$rank',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: rank <= 4
                                  ? RifKooraPalette.accentBlue
                                  : RifKooraPalette.textMuted,
                            ),
                          ),
                        ),
                        _teamLogo(item['logo']?.toString(), size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 6,
                          child: Text(
                            item['team']?.toString() ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                              color: _textMain,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 30,
                          child: Text(
                            '${item['played'] ?? 0}',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: _textMain),
                          ),
                        ),
                        SizedBox(
                          width: 48,
                          child: Text(
                            '${item['gf'] ?? 0}/${item['ga'] ?? 0}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: RifKooraPalette.textMuted),
                          ),
                        ),
                        SizedBox(
                          width: 36,
                          child: Text(
                            '${item['points'] ?? 0}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: RifKooraPalette.gold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaguesTab() {
    final allNamesSet = <String>{};
    final leagueLogos = _leagueLogosMap();
    final orderMap = _leagueOrderMap();

    for (final rawLeague in _leagues) {
      if (!_isJsonMap(rawLeague)) continue;
      final l = _toJsonMap(rawLeague);
      if (l['name'] != null) {
        allNamesSet.add(l['name'].toString());
      }
    }
    for (final k in _standings.keys) {
      allNamesSet.add(k);
    }
    for (final rawMatch in _matches) {
      if (!_isJsonMap(rawMatch)) continue;
      final m = _toJsonMap(rawMatch);
      if (m['league'] != null) allNamesSet.add(m['league'].toString());
    }

    final leagueList = allNamesSet.toList()
      ..sort((a, b) => (orderMap[a] ?? 99).compareTo(orderMap[b] ?? 99));

    if (leagueList.isEmpty) {
      return const Center(
        child: Text(
          'لا تتوفر بطولات حالياً.',
          style: TextStyle(color: RifKooraPalette.textMuted),
        ),
      );
    }

    return RefreshIndicator(
      color: RifKooraPalette.accentBlue,
      onRefresh: () => _loadData(),
      child: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: leagueList.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, idx) {
          final name = leagueList[idx];
          final logo = leagueLogos[name];
          final hasStanding = _standings.containsKey(name);
          final hasScorers = _topScorers.containsKey(name);
          final matchesCount = _matches.where((rawMatch) {
            if (!_isJsonMap(rawMatch)) return false;
            return _toJsonMap(rawMatch)['league']?.toString() == name;
          }).length;

          return InkWell(
            onTap: () {
              if (hasStanding) {
                setState(() {
                  _selectedStandingLeague = name;
                  _currentIndex = 1;
                });
              } else if (hasScorers) {
                setState(() {
                  _selectedScorerLeague = name;
                  _currentIndex = 3;
                });
              } else {
                setState(() {
                  _selectedLeagueFilter = name;
                  _currentIndex = 0;
                });
              }
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _cardAlt,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: RifKooraPalette.gold.withValues(alpha: 0.3)),
                    ),
                    child: (logo != null && logo.isNotEmpty)
                        ? Padding(
                            padding: const EdgeInsets.all(6),
                            child: Image.network(
                              logo,
                              fit: BoxFit.contain,
                              headers: AppConfig.imageHeaders,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.emoji_events,
                                color: RifKooraPalette.gold,
                                size: 22,
                              ),
                            ),
                          )
                        : const Icon(
                            Icons.emoji_events,
                            color: RifKooraPalette.gold,
                            size: 22,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: _textMain,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (hasStanding)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: RifKooraPalette.accentBlue
                                      .withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'الترتيب متاح',
                                  style: TextStyle(
                                    color: RifKooraPalette.accentBlue,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            if (matchesCount > 0)
                              Text(
                                '$matchesCount مباراة',
                                style: const TextStyle(
                                  color: RifKooraPalette.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right,
                      color: RifKooraPalette.textMuted),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildScorersTab() {
    final leagueNames = _topScorers.keys.toList();
    if (leagueNames.isEmpty) {
      return const Center(
        child: Text(
          'لا تتوفر بيانات الهدافين حالياً.',
          style: TextStyle(color: RifKooraPalette.textMuted),
        ),
      );
    }

    final activeLeague = (_selectedScorerLeague != null &&
            _topScorers.containsKey(_selectedScorerLeague))
        ? _selectedScorerLeague!
        : leagueNames.first;
    final rows = _toJsonList(_topScorers[activeLeague]);

    return RefreshIndicator(
      color: RifKooraPalette.accentBlue,
      onRefresh: () => _loadData(),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _buildLeaguesHorizontalBar(
            leagueNames: leagueNames,
            selectedLeague: activeLeague,
            onSelect: (name) => setState(() => _selectedScorerLeague = name),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Column(
              children: rows.asMap().entries.map((entry) {
                final index = entry.key;
                final rawItem = entry.value;
                if (!_isJsonMap(rawItem)) return const SizedBox.shrink();
                final item = _toJsonMap(rawItem);
                final isLast = index == rows.length - 1;
                final photo = (item['photo'] ?? '').toString();

                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    border: isLast
                        ? null
                        : Border(
                            bottom: BorderSide(color: _border, width: 0.7)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: RifKooraPalette.gold.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${item['goals'] ?? 0} هدف',
                          style: const TextStyle(
                            color: RifKooraPalette.gold,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              item['player']?.toString() ?? '',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                color: _textMain,
                              ),
                            ),
                            Text(
                              item['team']?.toString() ?? '',
                              style: const TextStyle(
                                color: RifKooraPalette.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${item['rank'] ?? (index + 1)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          color: RifKooraPalette.accentBlue,
                        ),
                      ),
                      const SizedBox(width: 10),
                      ClipOval(
                        child: Container(
                          width: 36,
                          height: 36,
                          color: _cardAlt,
                          child: photo.isNotEmpty
                              ? Image.network(
                                  photo,
                                  fit: BoxFit.cover,
                                  headers: AppConfig.imageHeaders,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.person,
                                    color: RifKooraPalette.textMuted,
                                    size: 20,
                                  ),
                                )
                              : const Icon(Icons.person,
                                  color: RifKooraPalette.textMuted, size: 20),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewsTab() {
    if (_news.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد أخبار منشورة حالياً.',
          style: TextStyle(color: RifKooraPalette.textMuted),
        ),
      );
    }

    const chips = ['الكل', 'مباريات', 'انتقالات', 'الأكثر قراءة'];
    final filteredNews = _selectedNewsChip == 'الكل'
        ? _news
        : _news.where((raw) {
            if (!_isJsonMap(raw)) return false;
            final lg = _toJsonMap(raw)['league']?.toString().toLowerCase() ?? '';
            return lg.contains(_selectedNewsChip.toLowerCase());
          }).toList();
    final items = filteredNews.isEmpty ? _news : filteredNews;
    final shorts = items.take(3).toList();

    return RefreshIndicator(
      color: RifKooraPalette.accentBlue,
      onRefresh: () => _loadData(),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: chips.map((chip) {
                final active = _selectedNewsChip == chip;
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedNewsChip = chip),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: active ? RifKooraPalette.accentBlue : _card,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                            color:
                                active ? RifKooraPalette.accentBlue : _border),
                      ),
                      child: Text(
                        chip,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active
                              ? Colors.white
                              : RifKooraPalette.textMuted,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'أخبار سريعة',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: _textMain,
                ),
              ),
              const Text(
                'عرض الكل',
                style: TextStyle(
                    fontSize: 12, color: RifKooraPalette.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 132,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: shorts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, idx) {
                final rawItem = shorts[idx];
                if (!_isJsonMap(rawItem)) return const SizedBox.shrink();
                final item = _toJsonMap(rawItem);
                String img = '';
                try {
                  img = ApiService.resolveNewsImage(item);
                } catch (_) {
                  img = '';
                }
                return GestureDetector(
                  onTap: () => _openNewsDetailsSheet(item, idx),
                  child: Container(
                    width: 124,
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (img.isNotEmpty)
                          Image.network(
                            img,
                            fit: BoxFit.cover,
                            headers: const {'User-Agent': 'Mozilla/5.0'},
                            errorBuilder: (_, __, ___) =>
                                Container(color: _cardAlt),
                          )
                        else
                          Container(color: _cardAlt),
                        Container(
                          alignment: Alignment.bottomRight,
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black87],
                            ),
                          ),
                          child: Text(
                            item['title']?.toString() ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'أبرز الأخبار',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: _textMain,
            ),
          ),
          const SizedBox(height: 10),
          ...items.asMap().entries.map((entry) {
            final idx = entry.key;
            final rawItem = entry.value;
            if (!_isJsonMap(rawItem)) return const SizedBox.shrink();
            final item = _toJsonMap(rawItem);
            final newsId = (item['id'] ?? idx).toString();
            String img = '';
            try {
              img = ApiService.resolveNewsImage(item);
            } catch (_) {
              img = '';
            }
            final commentsCount = _toJsonList(item['comments']).length +
                _toJsonList(_localNewsComments[newsId]).length;

            return GestureDetector(
              onTap: () => _openNewsDetailsSheet(item, idx),
              child: Container(
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (img.isNotEmpty)
                      Image.network(
                        img,
                        width: double.infinity,
                        height: 175,
                        fit: BoxFit.cover,
                        headers: const {'User-Agent': 'Mozilla/5.0'},
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['title']?.toString() ?? '',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: _textMain,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                item['date']?.toString() ?? '',
                                style: const TextStyle(
                                    color: RifKooraPalette.textMuted,
                                    fontSize: 11.5),
                              ),
                              Text(
                                '$commentsCount • التفاصيل',
                                style: const TextStyle(
                                  color: RifKooraPalette.gold,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  void _openNewsDetailsSheet(dynamic rawItem, int idx) {
    final map = _toJsonMap(rawItem);
    final newsId = (map['id'] ?? idx).toString();
    String img = '';
    try {
      img = ApiService.resolveNewsImage(map);
    } catch (_) {
      img = '';
    }
    final commentCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final remoteList = _toJsonList(map['comments']);
          final localList = _toJsonList(_localNewsComments[newsId]);
          final allComments = <dynamic>[...remoteList, ...localList];

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.78,
              maxChildSize: 0.94,
              builder: (_, scrollCtrl) => Directionality(
                textDirection: TextDirection.rtl,
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (img.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(img, fit: BoxFit.cover),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      map['title']?.toString() ?? '',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        color: _textMain,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      (map['content'] ?? map['summary'] ?? '').toString(),
                      style: TextStyle(
                          fontSize: 14, height: 1.6, color: _textMain),
                    ),
                    const Divider(height: 28),
                    Text(
                      'التعليقات (${allComments.length})',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: _textMain,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...allComments.map((rawComment) {
                      final cm = _toJsonMap(rawComment);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _cardAlt,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cm['author']?.toString() ?? 'زائر',
                              style: const TextStyle(
                                color: RifKooraPalette.gold,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(cm['text']?.toString() ?? ''),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: commentCtrl,
                            decoration: const InputDecoration(
                              hintText: 'اكتب تعليقك...',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: RifKooraPalette.accentBlue,
                          ),
                          onPressed: () {
                            final txt = commentCtrl.text.trim();
                            if (txt.isEmpty) return;
                            final currentList =
                                _toJsonList(_localNewsComments[newsId]);
                            _localNewsComments[newsId] = <dynamic>[
                              ...currentList,
                              <String, dynamic>{
                                'author': 'متابع RifKoora',
                                'text': txt,
                              },
                            ];
                            commentCtrl.clear();
                            setSheetState(() {});
                            setState(() {});
                          },
                          child: const Text('إرسال',
                              style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
