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

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
    };

    try {
      await AdService.init();
    } catch (_) {
      // تجنب إيقاف التطبيق عند الإقلاع إذا فشلت تهيئة الإعلانات
    }

    runApp(const RifGoalApp());
  }, (Object error, StackTrace stackTrace) {
    // منع الخروج الفوري من الأخطاء غير الملتقطة في Zone
  });
}

class RifGoalApp extends StatefulWidget {
  const RifGoalApp({super.key});

  @override
  State<RifGoalApp> createState() => _RifGoalAppState();
}

class _RifGoalAppState extends State<RifGoalApp> {
  bool _isDark = false;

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
              scaffoldBackgroundColor: const Color(0xFF0B1120),
              primaryColor: AppConfig.lightBlue,
              cardColor: const Color(0xFF1E293B),
              appBarTheme: const AppBarTheme(
                backgroundColor: Color(0xFF0F172A),
                elevation: 0,
                centerTitle: false,
              ),
            )
          : ThemeData.light().copyWith(
              scaffoldBackgroundColor: AppConfig.pageBg,
              primaryColor: AppConfig.primaryBlue,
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
  String? _selectedStandingLeague;
  String? _selectedScorerLeague;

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
      backgroundColor: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const Text(
                  '⚙️ إعدادات التطبيق',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  activeThumbColor: AppConfig.primaryBlue,
                  secondary: const Icon(Icons.dark_mode,
                      color: AppConfig.primaryBlue),
                  title: const Text('الوضع الليلي الداكن',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  value: widget.isDark,
                  onChanged: (val) {
                    widget.onThemeChanged(val);
                    setSheetState(() {});
                  },
                ),
                ListTile(
                  leading:
                      const Icon(Icons.refresh, color: AppConfig.primaryBlue),
                  title: const Text('تحديث النتائج والبيانات الآن',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _loadData();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.mail_outline,
                      color: AppConfig.primaryBlue),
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
                      color: AppConfig.primaryBlue),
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
                  leading: Icon(Icons.info_outline, color: Colors.grey),
                  title: Text('إصدار التطبيق'),
                  trailing: Text('RifKoora 4.4 Pro',
                      style: TextStyle(color: Colors.grey)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAppLogoBadge() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Image.asset(
        'assets/fonts/icon.png',
        width: 34,
        height: 34,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Image.network(
          'https://rifkoora.pages.dev/icon.png',
          width: 34,
          height: 34,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF14532D), Color(0xFF16A34A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(9),
            ),
            child:
                const Icon(Icons.sports_soccer, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _settings['siteTitle']?.toString().isNotEmpty == true
        ? _settings['siteTitle'].toString()
        : 'RifKoora';
    final announcement = _settings['announcement']?.toString() ?? '';

    return Scaffold(
      backgroundColor:
          widget.isDark ? const Color(0xFF0B1120) : AppConfig.pageBg,
      appBar: AppBar(
        backgroundColor: widget.isDark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0.5,
        title: Row(
          children: [
            _buildAppLogoBadge(),
            const SizedBox(width: 9),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: widget.isDark ? Colors.white : AppConfig.textDark,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppConfig.softBlue,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'مباشر',
                style: TextStyle(
                  color: AppConfig.primaryBlue,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.settings,
                color: widget.isDark ? Colors.white70 : AppConfig.textGray),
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
                ),
              ),
              child: Text(
                '📢 $announcement',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.white),
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(
                    child:
                        CircularProgressIndicator(color: AppConfig.primaryBlue),
                  )
                : _errorMsg != null && _matches.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_errorMsg!,
                                style:
                                    const TextStyle(color: AppConfig.textGray)),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppConfig.primaryBlue,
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
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        type: BottomNavigationBarType.fixed,
        backgroundColor: widget.isDark ? const Color(0xFF0F172A) : Colors.white,
        selectedItemColor: AppConfig.primaryBlue,
        unselectedItemColor: AppConfig.textGray,
        selectedLabelStyle:
            const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
        unselectedLabelStyle: const TextStyle(fontSize: 11),
        onTap: (idx) => setState(() => _currentIndex = idx),
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.sports_soccer), label: 'المباريات'),
          BottomNavigationBarItem(
              icon: Icon(Icons.leaderboard), label: 'الترتيب'),
          BottomNavigationBarItem(
              icon: Icon(Icons.shield_outlined), label: 'البطولات'),
          BottomNavigationBarItem(
              icon: Icon(Icons.emoji_events), label: 'الهدافون'),
          BottomNavigationBarItem(icon: Icon(Icons.article), label: 'الأخبار'),
        ],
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
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppConfig.primaryBlue
                      : (widget.isDark
                          ? const Color(0xFF1E293B)
                          : Colors.white),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? AppConfig.primaryBlue
                        : AppConfig.borderColor,
                  ),
                ),
                child: Text(
                  name,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : (widget.isDark ? Colors.white70 : AppConfig.textDark),
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildLeaguesTab() {
    final allNamesSet = <String>{};
    final leagueLogos = <String, String>{};
    final orderMap = <String, int>{};

    for (final rawLeague in _leagues) {
      if (!_isJsonMap(rawLeague)) continue;
      final l = _toJsonMap(rawLeague);
      if (l['name'] != null) {
        final name = l['name'].toString();
        allNamesSet.add(name);
        orderMap[name] = _parseOrder(l['order']);
        if (l['logo'] != null && l['logo'].toString().isNotEmpty) {
          leagueLogos[name] = l['logo'].toString();
        }
      }
    }
    for (final k in _standings.keys) {
      allNamesSet.add(k);
    }
    for (final rawMatch in _matches) {
      if (!_isJsonMap(rawMatch)) continue;
      final m = _toJsonMap(rawMatch);
      if (m['league'] != null) {
        allNamesSet.add(m['league'].toString());
      }
    }

    final leagueList = allNamesSet.toList()
      ..sort((a, b) => (orderMap[a] ?? 99).compareTo(orderMap[b] ?? 99));

    if (leagueList.isEmpty) {
      return const Center(
        child: Text('لا تتوفر بطولات حالياً.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }

    return RefreshIndicator(
      color: AppConfig.primaryBlue,
      onRefresh: () => _loadData(),
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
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
                setState(() => _currentIndex = 0);
              }
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppConfig.borderColor),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppConfig.softBlue,
                      borderRadius: BorderRadius.circular(12),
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
                                color: AppConfig.primaryBlue,
                                size: 22,
                              ),
                            ),
                          )
                        : const Icon(
                            Icons.emoji_events,
                            color: AppConfig.primaryBlue,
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
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: widget.isDark
                                ? Colors.white
                                : AppConfig.textDark,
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
                                  color: AppConfig.softBlue,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'الترتيب متاح',
                                  style: TextStyle(
                                    color: AppConfig.primaryBlue,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            if (matchesCount > 0)
                              Text(
                                '$matchesCount مباراة مجدولة',
                                style: const TextStyle(
                                  color: AppConfig.textGray,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppConfig.textGray),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMatchesTab() {
    final liveMatches = _matches.where((rawMatch) {
      if (!_isJsonMap(rawMatch)) return false;
      return ApiService.isMatchLive(_toJsonMap(rawMatch));
    }).toList();

    final displayedMatches = _liveOnly
        ? liveMatches
        : _matches.where((rawMatch) {
            if (!_isJsonMap(rawMatch)) return false;
            final m = _toJsonMap(rawMatch);
            return ApiService.getLocalMatchDate(m, _selectedLocalDate) ==
                _selectedLocalDate;
          }).toList();

    final grouped = <String, List<dynamic>>{};
    for (final rawMatch in displayedMatches) {
      if (!_isJsonMap(rawMatch)) continue;
      final m = _toJsonMap(rawMatch);
      final lg = m['league']?.toString() ?? 'بطولات متنوعة';
      grouped.putIfAbsent(lg, () => <dynamic>[]).add(m);
    }

    final orderMap = <String, int>{};
    for (final rawLeague in _leagues) {
      if (!_isJsonMap(rawLeague)) continue;
      final l = _toJsonMap(rawLeague);
      if (l['name'] != null) {
        orderMap[l['name'].toString()] = _parseOrder(l['order']);
      }
    }
    final sortedLeagues = grouped.keys.toList()
      ..sort((a, b) => (orderMap[a] ?? 99).compareTo(orderMap[b] ?? 99));

    return RefreshIndicator(
      color: AppConfig.primaryBlue,
      onRefresh: () => _loadData(),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _buildWeekDaysStrip(),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _liveOnly
                    ? '🔴 المباريات المباشرة (${displayedMatches.length})'
                    : '📅 $_selectedLocalDate (${displayedMatches.length})',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: widget.isDark ? Colors.white : AppConfig.textDark),
              ),
              InkWell(
                onTap: () => setState(() => _liveOnly = !_liveOnly),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _liveOnly
                        ? Colors.red.withValues(alpha: 0.12)
                        : (widget.isDark
                            ? const Color(0xFF1E293B)
                            : Colors.white),
                    border: Border.all(
                      color: _liveOnly ? Colors.red : AppConfig.borderColor,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.circle, size: 10, color: Colors.red),
                      const SizedBox(width: 6),
                      Text(
                        'مباشر (${liveMatches.length})',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: widget.isDark
                                ? Colors.white
                                : AppConfig.textDark),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (sortedLeagues.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppConfig.borderColor),
              ),
              child: const Center(
                child: Text(
                  'لا توجد مباريات مجدولة في هذا اليوم.',
                  style: TextStyle(color: AppConfig.textGray),
                ),
              ),
            )
          else
            ...sortedLeagues.map((lg) => _buildLeagueCard(lg, grouped[lg]!)),
        ],
      ),
    );
  }

  Widget _buildWeekDaysStrip() {
    const daysAr = [
      'الأحد',
      'الإثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت'
    ];
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 10,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final offset = index - 2;
          final date = DateTime.now().add(Duration(days: offset));
          final iso = ApiService.toLocalIsoDate(date);
          final label = offset == 0
              ? 'اليوم'
              : offset == 1
                  ? 'غداً'
                  : offset == -1
                      ? 'أمس'
                      : offset == -2
                          ? 'أول أمس'
                          : daysAr[date.weekday % 7];
          final count = _matches.where((rawMatch) {
            if (!_isJsonMap(rawMatch)) return false;
            return ApiService.getLocalMatchDate(
                    _toJsonMap(rawMatch), _selectedLocalDate) ==
                iso;
          }).length;
          final isSelected = !_liveOnly && iso == _selectedLocalDate;

          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedLocalDate = iso;
                _liveOnly = false;
              });
            },
            child: Container(
              width: 86,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppConfig.primaryBlue
                    : (widget.isDark ? const Color(0xFF1E293B) : Colors.white),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      isSelected ? AppConfig.primaryBlue : AppConfig.borderColor,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isSelected
                              ? Colors.white
                              : (widget.isDark
                                  ? Colors.white
                                  : AppConfig.textDark))),
                  Text(iso.length >= 10 ? iso.substring(5) : iso,
                      style: TextStyle(
                          fontSize: 11,
                          color:
                              isSelected ? Colors.white70 : AppConfig.textGray)),
                  const SizedBox(height: 2),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('$count',
                        style: TextStyle(
                            fontSize: 11,
                            color:
                                isSelected ? Colors.white : AppConfig.textDark)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLeagueCard(String leagueName, List<dynamic> leagueMatches) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppConfig.borderColor),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: widget.isDark
                  ? const Color(0xFF273549)
                  : const Color(0xFFF1F5F9),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(13)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('🏆 $leagueName',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color:
                            widget.isDark ? Colors.white : AppConfig.textDark)),
                Text('${leagueMatches.length}',
                    style: const TextStyle(
                        color: AppConfig.textGray, fontSize: 12)),
              ],
            ),
          ),
          ...leagueMatches.map((m) => _buildMatchRow(m)),
        ],
      ),
    );
  }

  Widget _buildMatchRow(dynamic rawMatch) {
    if (!_isJsonMap(rawMatch)) return const SizedBox.shrink();
    final m = _toJsonMap(rawMatch);

    final status = (m['status'] ?? 'NS').toString().toUpperCase();
    final isLive = ApiService.isMatchLive(m);
    final localTime = ApiService.getLocalMatchTime(m);
    final channel = m['channel']?.toString() ?? '';
    final commentator = m['commentator']?.toString() ?? '';
    final stadium = m['stadium']?.toString() ?? '';
    final pulse = DateTime.now().second % 2 == 0;
    final minStr = ApiService.computeLiveMinute(m);
    final liveText =
        'مباشر ${minStr.isNotEmpty ? minStr : ''}${pulse ? ' •' : ''}';

    final meta = <String>[
      if (channel.isNotEmpty) '📺 $channel',
      if (commentator.isNotEmpty) '🎙️ $commentator',
      if (stadium.isNotEmpty) '🏟️ $stadium',
    ];

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MatchDetailsPage(
              match: m,
              isDark: widget.isDark,
              isLive: ApiService.isMatchLive(m),
              liveMinute: ApiService.computeLiveMinute(m),
              localTime: ApiService.getLocalMatchTime(m),
              leagueStandings:
                  _toJsonList(_standings[m['league']?.toString() ?? '']),
              onLoadDetails: () => ApiService.fetchSingleMatchDetails(m),
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: const BoxDecoration(
          border:
              Border(top: BorderSide(color: AppConfig.borderColor, width: 0.6)),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Text(
                          m['home']?.toString() ?? '',
                          textAlign: TextAlign.left,
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: widget.isDark
                                  ? Colors.white
                                  : AppConfig.textDark),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _teamLogo(m['homeLogo']?.toString()),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: widget.isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color:
                          isLive ? Colors.redAccent : AppConfig.borderColor,
                    ),
                  ),
                  child: Column(
                    children: [
                      if (!isLive && status == 'NS')
                        Text(localTime,
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: widget.isDark
                                    ? Colors.white
                                    : AppConfig.textDark))
                      else
                        Text(
                          '${m['scoreHome'] ?? 0} - ${m['scoreAway'] ?? 0}',
                          style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: widget.isDark
                                  ? Colors.white
                                  : AppConfig.textDark),
                        ),
                      const SizedBox(height: 2),
                      if (isLive)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            liveText,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.redAccent,
                            ),
                          ),
                        )
                      else
                        Text(
                          status == 'FT' ? 'انتهت' : 'لم تبدأ',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: status == 'FT'
                                ? AppConfig.textGray
                                : AppConfig.primaryBlue,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      _teamLogo(m['awayLogo']?.toString()),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          m['away']?.toString() ?? '',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: widget.isDark
                                  ? Colors.white
                                  : AppConfig.textDark),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (meta.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                meta.join(' • '),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 11.5, color: AppConfig.textGray),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _teamLogo(String? url, {double size = 26}) {
    if (url == null || url.isEmpty) {
      return CircleAvatar(
        radius: size / 2,
        backgroundColor:
            widget.isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        child: Icon(Icons.shield, size: size * 0.58, color: AppConfig.textGray),
      );
    }
    return ClipOval(
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.contain,
        headers: AppConfig.imageHeaders,
        errorBuilder: (_, __, ___) => CircleAvatar(
          radius: size / 2,
          backgroundColor:
              widget.isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          child:
              Icon(Icons.shield, size: size * 0.58, color: AppConfig.textGray),
        ),
      ),
    );
  }

  Widget _buildStandingsTab() {
    final leagueNames = _standings.keys.toList();
    if (leagueNames.isEmpty) {
      return const Center(
          child: Text('لا تتوفر جداول ترتيب حالياً.',
              style: TextStyle(color: AppConfig.textGray)));
    }

    final activeLeague = (_selectedStandingLeague != null &&
            _standings.containsKey(_selectedStandingLeague))
        ? _selectedStandingLeague!
        : leagueNames.first;
    final rows = _toJsonList(_standings[activeLeague]);

    final headerColor = widget.isDark
        ? const Color(0xFF273549)
        : const Color(0xFFF1F5F9);

    return RefreshIndicator(
      color: AppConfig.primaryBlue,
      onRefresh: () => _loadData(),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _buildLeaguesHorizontalBar(
            leagueNames: leagueNames,
            selectedLeague: activeLeague,
            onSelect: (name) => setState(() => _selectedStandingLeague = name),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppConfig.borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Container(
                  color: headerColor,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 24,
                        child: Text(
                          '#',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: AppConfig.textGray),
                        ),
                      ),
                      const Expanded(
                        flex: 5,
                        child: Text(
                          'الفريق',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: AppConfig.textGray),
                        ),
                      ),
                      _statHeaderCell('لعب'),
                      _statHeaderCell('ف'),
                      _statHeaderCell('ت'),
                      _statHeaderCell('خ'),
                      const SizedBox(
                        width: 38,
                        child: Text(
                          'أهداف',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11.5,
                              color: AppConfig.textGray),
                        ),
                      ),
                      const SizedBox(
                        width: 32,
                        child: Text(
                          'نقاط',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: AppConfig.primaryBlue),
                        ),
                      ),
                    ],
                  ),
                ),
                ...rows.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final rawItem = entry.value;
                  if (!_isJsonMap(rawItem)) return const SizedBox.shrink();
                  final item = _toJsonMap(rawItem);
                  final isLast = idx == rows.length - 1;
                  final rank = _parseOrder(item['rank'] ?? (idx + 1));
                  final goalsText = '${item['gf'] ?? 0}:${item['ga'] ?? 0}';

                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    decoration: BoxDecoration(
                      border: isLast
                          ? null
                          : const Border(
                              bottom: BorderSide(
                                  color: AppConfig.borderColor, width: 0.6)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            decoration: BoxDecoration(
                              color: rank <= 4
                                  ? AppConfig.softBlue
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '$rank',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                                color: rank <= 4
                                    ? AppConfig.primaryBlue
                                    : (widget.isDark
                                        ? Colors.white70
                                        : AppConfig.textDark),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 5,
                          child: Row(
                            children: [
                              const SizedBox(width: 4),
                              _teamLogo(item['logo']?.toString(), size: 20),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  item['team']?.toString() ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                    color: widget.isDark
                                        ? Colors.white
                                        : AppConfig.textDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _statValueCell('${item['played'] ?? 0}'),
                        _statValueCell('${item['win'] ?? 0}'),
                        _statValueCell('${item['draw'] ?? 0}'),
                        _statValueCell('${item['lose'] ?? 0}'),
                        SizedBox(
                          width: 38,
                          child: Text(
                            goalsText,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 11, color: AppConfig.textGray),
                          ),
                        ),
                        SizedBox(
                          width: 32,
                          child: Text(
                            '${item['points'] ?? 0}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: AppConfig.primaryBlue,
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

  Widget _statHeaderCell(String label) {
    return SizedBox(
      width: 24,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 11.5,
          color: AppConfig.textGray,
        ),
      ),
    );
  }

  Widget _statValueCell(String value) {
    return SizedBox(
      width: 24,
      child: Text(
        value,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          color: widget.isDark ? Colors.white70 : AppConfig.textDark,
        ),
      ),
    );
  }

  Widget _buildScorersTab() {
    final leagueNames = _topScorers.keys.toList();
    if (leagueNames.isEmpty) {
      return const Center(
          child: Text('لا تتوفر بيانات الهدافين حالياً.',
              style: TextStyle(color: AppConfig.textGray)));
    }

    final activeLeague = (_selectedScorerLeague != null &&
            _topScorers.containsKey(_selectedScorerLeague))
        ? _selectedScorerLeague!
        : leagueNames.first;
    final rows = _toJsonList(_topScorers[activeLeague]);

    return RefreshIndicator(
      color: AppConfig.primaryBlue,
      onRefresh: () => _loadData(),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _buildLeaguesHorizontalBar(
            leagueNames: leagueNames,
            selectedLeague: activeLeague,
            onSelect: (name) => setState(() => _selectedScorerLeague = name),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppConfig.borderColor),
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
                        : const Border(
                            bottom: BorderSide(
                                color: AppConfig.borderColor, width: 0.7)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppConfig.softBlue,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${item['goals'] ?? 0} هدف',
                          style: const TextStyle(
                            color: AppConfig.primaryBlue,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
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
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: widget.isDark
                                    ? Colors.white
                                    : AppConfig.textDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item['team']?.toString() ?? '',
                              style: const TextStyle(
                                color: AppConfig.textGray,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        children: [
                          Text(
                            '${item['rank'] ?? (index + 1)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              color: AppConfig.primaryBlue,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ClipOval(
                            child: Container(
                              width: 36,
                              height: 36,
                              color: AppConfig.softBlue,
                              child: photo.isNotEmpty
                                  ? Image.network(
                                      photo,
                                      fit: BoxFit.cover,
                                      headers: AppConfig.imageHeaders,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.person,
                                        color: AppConfig.primaryBlue,
                                        size: 20,
                                      ),
                                    )
                                  : const Icon(Icons.person,
                                      color: AppConfig.primaryBlue, size: 20),
                            ),
                          ),
                        ],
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
          child: Text('لا توجد أخبار منشورة حالياً.',
              style: TextStyle(color: AppConfig.textGray)));
    }

    return RefreshIndicator(
      color: AppConfig.primaryBlue,
      onRefresh: () => _loadData(),
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _news.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, idx) {
          final rawItem = _news[idx];
          if (!_isJsonMap(rawItem)) return const SizedBox.shrink();
          final item = _toJsonMap(rawItem);
          final newsId = (item['id'] ?? idx).toString();
          String img = '';
          try {
            img = ApiService.resolveNewsImage(item);
          } catch (_) {
            img = '';
          }
          final remoteComments = _toJsonList(item['comments']).length;
          final localComments = _toJsonList(_localNewsComments[newsId]).length;
          final commentsCount = remoteComments + localComments;

          return InkWell(
            onTap: () => _openNewsDetailsSheet(item, idx),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppConfig.borderColor),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (img.isNotEmpty)
                    Image.network(
                      img,
                      width: double.infinity,
                      fit: BoxFit.fitWidth,
                      headers: const {'User-Agent': 'Mozilla/5.0'},
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['league']?.toString() ?? 'أخبار الرياضة',
                          style: const TextStyle(
                            color: AppConfig.primaryBlue,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item['title']?.toString() ?? '',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: widget.isDark
                                  ? Colors.white
                                  : AppConfig.textDark),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '📅 ${item['date'] ?? ''}',
                              style: const TextStyle(
                                  color: AppConfig.textGray, fontSize: 12),
                            ),
                            Text(
                              '💬 $commentsCount • اقرأ التفاصيل ›',
                              style: const TextStyle(
                                color: AppConfig.primaryBlue,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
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
        },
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
      backgroundColor: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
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
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      (map['content'] ?? map['summary'] ?? '').toString(),
                      style: const TextStyle(fontSize: 14, height: 1.6),
                    ),
                    const Divider(height: 28),
                    Text('💬 التعليقات (${allComments.length})',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    ...allComments.map((rawComment) {
                      final cm = _toJsonMap(rawComment);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: widget.isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(cm['author']?.toString() ?? 'زائر',
                                style: const TextStyle(
                                    color: AppConfig.primaryBlue,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12)),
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
                              backgroundColor: AppConfig.primaryBlue),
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
