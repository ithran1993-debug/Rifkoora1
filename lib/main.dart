import 'dart:async';
import 'dart:convert';
import 'dart:core';
import 'dart:core' as core;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const RifGoalApp());
}

class RifGoalApp extends StatefulWidget {
  const RifGoalApp({super.key});

  @override
  State<RifGoalApp> createState() => _RifGoalAppState();
}

class _RifGoalAppState extends State<RifGoalApp> {
  bool _isDark = false; // الوضع الافتراضي فاتح مثل الصورة

  void _toggleTheme(bool val) {
    setState(() => _isDark = val);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RifGoal',
      debugShowCheckedModeBanner: false,
      theme: _isDark
          ? ThemeData.dark().copyWith(
              scaffoldBackgroundColor: const Color(0xFF0B1120),
              primaryColor: const Color(0xFF3B82F6),
              cardColor: const Color(0xFF1E293B),
              appBarTheme: const AppBarTheme(
                backgroundColor: Color(0xFF0F172A),
                elevation: 0,
                centerTitle: false,
              ),
            )
          : ThemeData.light().copyWith(
              scaffoldBackgroundColor: const Color(0xFFF5F7FA),
              primaryColor: const Color(0xFF2563EB),
              cardColor: Colors.white,
              appBarTheme: const AppBarTheme(
                backgroundColor: Colors.white,
                foregroundColor: Color(0xFF1E293B),
                elevation: 0.5,
                centerTitle: false,
              ),
            ),
      builder: (context, child) {
        return Directionality(textDirection: TextDirection.rtl, child: child!);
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
  static const String baseUrl = 'https://rifkoora.pages.dev/';
  static const String proxyBaseUrl = 'https://rifgoal-proxy.ithran1993.workers.dev';
  static const String dataUrl = '$proxyBaseUrl/';

  // ألوان التصميم الجديد (مطابقة للصورة الأولى)
  static const Color primaryBlue = Color(0xFF2563EB);
  static const Color lightBlue = Color(0xFF3B82F6);
  static const Color softBlue = Color(0xFFDBEAFE);
  static const Color cardBg = Colors.white;
  static const Color pageBg = Color(0xFFF5F7FA);
  static const Color borderColor = Color(0xFFE2E8F0);
  static const Color textDark = Color(0xFF1E293B);
  static const Color textGray = Color(0xFF64748B);

  int _currentIndex = 0;
  bool _isLoading = true;
  String? _errorMsg;
  Timer? _autoRefreshTimer;
  Timer? _secondTickTimer;
  Timer? _liveDetailsTimer;

  core.Map<String, dynamic> _settings = {'siteTitle': 'ريف جول', 'announcement': ''};
  List<dynamic> _leagues = [];
  List<dynamic> _matches = [];
  core.Map<String, dynamic> _standings = {};
  core.Map<String, dynamic> _topScorers = {};
  List<dynamic> _news = [];
  final core.Map<String, List<core.Map<String, String>>> _localNewsComments = {};

  late String _selectedLocalDate;
  late String _lastTodayIso;
  bool _liveOnly = false;
  String? _selectedStandingLeague;
  String? _selectedScorerLeague;

  @override
  void initState() {
    super.initState();
    _lastTodayIso = _toLocalIsoDate(DateTime.now());
    _selectedLocalDate = _lastTodayIso;
    _fetchAppData();

    _autoRefreshTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _fetchAppData(silent: true),
    );
    _secondTickTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onSecondTick(),
    );
    _liveDetailsTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _pollLiveMatchesFrom365(),
    );
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _secondTickTimer?.cancel();
    _liveDetailsTimer?.cancel();
    super.dispose();
  }

  // ========== باقي الدوال تبقى كما هي (المنطق) ==========
  // (يمكنك الإبقاء على كل دوال الـ fetch و _isMatchLive و _computeLiveMinute ... كما هي)

  DateTime? _parseMatchStart(dynamic m) {
    final ts = m['timestamp']?.toString() ?? '';
    if (ts.isNotEmpty) {
      final hasZone = ts.endsWith('Z') || ts.contains('+');
      final p = DateTime.tryParse(hasZone ? ts : '${ts}Z');
      if (p != null) return p.toUtc();
    }
    final d = m['date']?.toString() ?? '';
    final t = m['time']?.toString() ?? '';
    if (d.isNotEmpty && t.contains(':')) {
      final localParsed = DateTime.tryParse('$d $t:00');
      if (localParsed != null) return localParsed.toUtc();
    }
    return null;
  }

  bool _isMatchLive(dynamic m) {
    final st = (m['status'] ?? '').toString().toUpperCase();
    if (['LIVE', '1H', '2H', 'HT', 'ET', 'PEN'].contains(st)) return true;
    if (st == 'NS') {
      final start = _parseMatchStart(m);
      if (start != null) {
        final diff = DateTime.now().toUtc().difference(start);
        if (diff.inSeconds >= 0 && diff.inMinutes <= 125) {
          return true;
        }
      }
    }
    return false;
  }

  void _onSecondTick() {
    if (!mounted) return;
    final now = DateTime.now();
    final todayIso = _toLocalIsoDate(now);
    bool needsRebuild = false;

    if (todayIso != _lastTodayIso) {
      _lastTodayIso = todayIso;
      _selectedLocalDate = todayIso;
      needsRebuild = true;
    }

    for (final item in _matches) {
      if (item is! core.Map) continue;
      if (_isMatchLive(item)) {
        if ((item['status'] ?? 'NS').toString().toUpperCase() == 'NS') {
          item['status'] = 'LIVE';
          item['scoreHome'] ??= 0;
          item['scoreAway'] ??= 0;
        }
        needsRebuild = true;
      }
    }

    if (needsRebuild) setState(() {});
  }

  String _computeLiveMinute(dynamic m) {
    final rawMin = (m['minute'] ?? '').toString().trim();
    if (rawMin.isNotEmpty) return rawMin;
    final start = _parseMatchStart(m);
    if (start == null) return '';
    final diffMin = DateTime.now().toUtc().difference(start).inMinutes;
    if (diffMin < 0) return '';
    if (diffMin <= 45) return "${diffMin < 1 ? 1 : diffMin}'";
    if (diffMin <= 60) return 'استراحة';
    final secondHalf = diffMin - 15;
    if (secondHalf <= 90) return "$secondHalf'";
    if (secondHalf <= 105) return "90+${secondHalf - 90}'";
    return '';
  }

  String _resolveNewsImage(dynamic item) {
    String raw = (item['image'] ??
            item['img'] ??
            item['imageUrl'] ??
            item['photo'] ??
            '')
        .toString()
        .trim();
    if (raw.isEmpty) return '';
    if (raw.startsWith('//')) return 'https:$raw';
    if (raw.startsWith('/')) return '\( baseUrl \){raw.substring(1)}';
    if (!raw.startsWith('http')) return '$baseUrl$raw';
    return raw;
  }

  Future<void> _pollLiveMatchesFrom365() async {
    // ... نفس الكود الأصلي بدون تغيير
    final todayIso = _toLocalIsoDate(DateTime.now());
    final hasToday = _matches.any(
      (m) => m is core.Map && _getLocalMatchDate(m) == todayIso,
    );
    if (!hasToday) return;

    try {
      final parts = todayIso.split('-');
      final dateParam = '\( {parts[2]}/ \){parts[1]}/${parts[0]}';
      final uri = Uri.parse('$proxyBaseUrl/365/today?date=$dateParam');
      final res = await http.get(uri).timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return;
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      final games = json['games'] is List ? json['games'] as List : [];
      if (games.isEmpty) return;

      final core.Map<String, dynamic> gameMap = {
        for (final g in games)
          if (g is core.Map && g['id'] != null) g['id'].toString(): g
      };

      bool changed = false;
      for (final m in _matches) {
        if (m is! core.Map) continue;
        final g = gameMap[m['id']?.toString() ?? ''];
        if (g == null) continue;

        final statusGroup = g['statusGroup'];
        final newStatus = statusGroup == 3
            ? 'LIVE'
            : (statusGroup == 4 ? 'FT' : 'NS');
        if (newStatus != 'NS') {
          final homeComp = g['homeCompetitor'] ?? {};
          final awayComp = g['awayCompetitor'] ?? {};
          final newHome = (homeComp['score'] as num?)?.toInt() ?? 0;
          final newAway = (awayComp['score'] as num?)?.toInt() ?? 0;
          final newMin = newStatus == 'LIVE'
              ? (g['gameTimeDisplay']?.toString() ??
                  (g['gameTime'] != null ? "${g['gameTime']}'" : 'مباشر'))
              : null;

          if (m['status'] != newStatus ||
              m['scoreHome'] != newHome ||
              m['scoreAway'] != newAway ||
              m['minute'] != newMin) {
            m['status'] = newStatus;
            m['scoreHome'] = newHome;
            m['scoreAway'] = newAway;
            m['minute'] = newMin;
            changed = true;
          }
        }
      }

      if (changed && mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _fetchSingleMatchDetails(dynamic m) async {
    // ... نفس الكود الأصلي
    final id = m['id']?.toString();
    if (id == null || id.isEmpty) return;

    try {
      final uri = Uri.parse('$proxyBaseUrl/365/match?id=$id');
      final res = await http.get(uri).timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return;
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      final g = json['game'] ?? json;
      if (g is! core.Map) return;

      final homeComp = g['homeCompetitor'] ?? {};
      final awayComp = g['awayCompetitor'] ?? {};
      final homeId = homeComp['id'];
      final statusGroup = g['statusGroup'];

      if (statusGroup == 3 || statusGroup == 4) {
        m['status'] = statusGroup == 3 ? 'LIVE' : 'FT';
        m['scoreHome'] = (homeComp['score'] as num?)?.toInt() ?? m['scoreHome'] ?? 0;
        m['scoreAway'] = (awayComp['score'] as num?)?.toInt() ?? m['scoreAway'] ?? 0;
        if (statusGroup == 3) {
          m['minute'] = g['gameTimeDisplay']?.toString() ?? m['minute'];
        }
      }

      final venue = g['venue'] is core.Map ? (g['venue']['name']?.toString() ?? '') : '';
      if (venue.isNotEmpty) m['stadium'] = venue;

      final rawEvents = g['events'] is List ? g['events'] as List : [];
      final mappedEvents = rawEvents.map((e) {
        final typeName = (e['eventType']?['name'] ?? '').toString();
        final isRed = typeName.contains('حمراء') || typeName.toLowerCase().contains('red');
        final isCard = isRed || typeName.contains('بطاقة') || typeName.toLowerCase().contains('card');
        return {
          'time': e['gameTimeDisplay'] ?? "${e['gameTime'] ?? ''}'",
          'type': isCard ? (isRed ? 'red_card' : 'yellow_card') : 'goal',
          'player': e['playerName'] ?? '',
          'isHome': e['competitorId'] == homeId,
        };
      }).toList();

      final rawStats = g['statistics'] is List ? g['statistics'] as List : [];
      final mappedStats = rawStats.map((s) {
        return {
          'title': s['name'] ?? '',
          'home': s['homeValue'] ?? '0',
          'away': s['awayValue'] ?? '0',
        };
      }).toList();

      List<dynamic> mapLineup(dynamic comp) {
        final members = comp?['lineups']?['members'] is List
            ? comp['lineups']['members'] as List
            : [];
        return members
            .where((p) => p['status'] == 1)
            .map((p) => {
                  'number': p['jerseyNumber'] ?? '',
                  'name': p['name'] ?? '',
                })
            .toList();
      }

      m['details'] = {
        'stadium': venue,
        'events': mappedEvents,
        'stats': mappedStats,
        'lineups': {
          'home': mapLineup(homeComp),
          'away': mapLineup(awayComp),
        },
      };
    } catch (_) {}
  }

  String _toLocalIsoDate(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _getLocalMatchDate(dynamic match) {
    final parsed = _parseMatchStart(match);
    if (parsed != null) return _toLocalIsoDate(parsed);
    final rawDate = match['date']?.toString() ?? _selectedLocalDate;
    return rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
  }

  String _getLocalMatchTime(dynamic match) {
    final parsed = _parseMatchStart(match)?.toLocal();
    if (parsed != null) {
      final h = parsed.hour.toString().padLeft(2, '0');
      final m = parsed.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }
    return match['time']?.toString() ?? '20:00';
  }

  Future<void> _fetchAppData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMsg = null;
      });
    }

    try {
      final uri = Uri.parse('\( dataUrl?t= \){DateTime.now().millisecondsSinceEpoch}');
      final response = await http.get(uri).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (!mounted) return;
        setState(() {
          _settings = decoded['settings'] is core.Map
              ? core.Map<String, dynamic>.from(decoded['settings'])
              : _settings;
          _leagues = decoded['leagues'] is List ? decoded['leagues'] : [];
          _matches = decoded['matches'] is List ? decoded['matches'] : [];
          _standings = decoded['standings'] is core.Map
              ? core.Map<String, dynamic>.from(decoded['standings'])
              : {};
          _topScorers = decoded['topScorers'] is core.Map
              ? core.Map<String, dynamic>.from(decoded['topScorers'])
              : {};
          _news = decoded['news'] is List ? decoded['news'] : [];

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

        _pollLiveMatchesFrom365();
      } else {
        throw Exception('HTTP ${response.statusCode}');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (!silent) _errorMsg = 'تعذر تحديث البيانات، اسحب للأسفل للمحاولة مجدداً.';
      });
    }
  }

  // ========== واجهة الإعدادات ==========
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
                  activeColor: primaryBlue,
                  secondary: Icon(Icons.dark_mode, color: primaryBlue),
                  title: const Text('الوضع الليلي الداكن',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  value: widget.isDark,
                  onChanged: (val) {
                    widget.onThemeChanged(val);
                    setSheetState(() {});
                  },
                ),
                ListTile(
                  leading: Icon(Icons.refresh, color: primaryBlue),
                  title: const Text('تحديث النتائج والبيانات الآن',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _fetchAppData();
                  },
                ),
                const ListTile(
                  leading: Icon(Icons.info_outline, color: Colors.grey),
                  title: Text('إصدار التطبيق'),
                  trailing: Text('RifGoal 3.8 Live',
                      style: TextStyle(color: Colors.grey)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ========== باقي الشيتات (تفاصيل المباراة والأخبار) يمكنك الإبقاء عليها كما هي مع تغيير الألوان الخضراء إلى primaryBlue ==========

  @override
  Widget build(BuildContext context) {
    final title = _settings['siteTitle']?.toString().isNotEmpty == true
        ? _settings['siteTitle'].toString()
        : 'ريف جول';
    final announcement = _settings['announcement']?.toString() ?? '';

    return Scaffold(
      backgroundColor: widget.isDark ? const Color(0xFF0B1120) : pageBg,
      appBar: AppBar(
        backgroundColor: widget.isDark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0.5,
        title: Row(
          children: [
            Icon(Icons.sports_soccer, color: primaryBlue),
            const SizedBox(width: 8),
            Text(title, style: TextStyle(
              fontWeight: FontWeight.bold,
              color: widget.isDark ? Colors.white : textDark,
            )),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: softBlue,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'مباشر',
                style: TextStyle(
                  color: primaryBlue,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.settings, color: widget.isDark ? Colors.white70 : textGray),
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
                ? Center(
                    child: CircularProgressIndicator(color: primaryBlue),
                  )
                : _errorMsg != null && _matches.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_errorMsg!, style: TextStyle(color: textGray)),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryBlue,
                              ),
                              onPressed: () => _fetchAppData(),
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
                          _buildScorersTab(),
                          _buildNewsTab(),
                        ],
                      ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        type: BottomNavigationBarType.fixed,
        backgroundColor: widget.isDark ? const Color(0xFF0F172A) : Colors.white,
        selectedItemColor: primaryBlue,
        unselectedItemColor: textGray,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        onTap: (idx) => setState(() => _currentIndex = idx),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.sports_soccer), label: 'المباريات'),
          BottomNavigationBarItem(icon: Icon(Icons.leaderboard), label: 'الترتيب'),
          BottomNavigationBarItem(icon: Icon(Icons.emoji_events), label: 'الهدافون'),
          BottomNavigationBarItem(icon: Icon(Icons.article), label: 'الأخبار'),
        ],
      ),
    );
  }

  // ========== شاشة المباريات ==========
  Widget _buildMatchesTab() {
    // ... (نفس المنطق)
    final liveMatches = _matches
        .where((m) => m is core.Map && _isMatchLive(m))
        .toList();
    final displayedMatches = _liveOnly
        ? liveMatches
        : _matches
            .where((m) => m is core.Map && _getLocalMatchDate(m) == _selectedLocalDate)
            .toList();

    final core.Map<String, List<dynamic>> grouped = {};
    for (final m in displayedMatches) {
      final lg = m['league']?.toString() ?? 'بطولات متنوعة';
      grouped.putIfAbsent(lg, () => []).add(m);
    }

    final core.Map<String, int> orderMap = {};
    for (final l in _leagues) {
      if (l is core.Map && l['name'] != null) {
        orderMap[l['name'].toString()] = (l['order'] as num?)?.toInt() ?? 99;
      }
    }
    final sortedLeagues = grouped.keys.toList()
      ..sort((a, b) => (orderMap[a] ?? 99).compareTo(orderMap[b] ?? 99));

    return RefreshIndicator(
      color: primaryBlue,
      onRefresh: () => _fetchAppData(),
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
                    : '📅 \( _selectedLocalDate ( \){displayedMatches.length})',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: widget.isDark ? Colors.white : textDark),
              ),
              InkWell(
                onTap: () => setState(() => _liveOnly = !_liveOnly),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _liveOnly
                        ? Colors.red.withOpacity(0.12)
                        : (widget.isDark ? const Color(0xFF1E293B) : Colors.white),
                    border: Border.all(
                      color: _liveOnly ? Colors.red : borderColor,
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
                            color: widget.isDark ? Colors.white : textDark),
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
                border: Border.all(color: borderColor),
              ),
              child: Center(
                child: Text(
                  'لا توجد مباريات مجدولة في هذا اليوم.',
                  style: TextStyle(color: textGray),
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
    const daysAr = ['الأحد', 'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 10,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final offset = index - 2;
          final date = DateTime.now().add(Duration(days: offset));
          final iso = _toLocalIsoDate(date);
          final label = offset == 0
              ? 'اليوم'
              : offset == 1
                  ? 'غداً'
                  : offset == -1
                      ? 'أمس'
                      : offset == -2
                          ? 'أول أمس'
                          : daysAr[date.weekday % 7];
          final count = _matches.where((m) => m is core.Map && _getLocalMatchDate(m) == iso).length;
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
                color: isSelected ? primaryBlue : (widget.isDark ? const Color(0xFF1E293B) : Colors.white),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? primaryBlue : borderColor,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: primaryBlue.withOpacity(0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        )
                      ]
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isSelected ? Colors.white : (widget.isDark ? Colors.white : textDark))),
                  Text(iso.substring(5),
                      style: TextStyle(
                          fontSize: 11,
                          color: isSelected ? Colors.white70 : textGray)),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('$count',
                        style: TextStyle(
                            fontSize: 11,
                            color: isSelected ? Colors.white : textDark)),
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
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          )
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF273549) : const Color(0xFFF1F5F9),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('🏆 $leagueName',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: widget.isDark ? Colors.white : textDark)),
                Text('${leagueMatches.length}',
                    style: TextStyle(color: textGray, fontSize: 12)),
              ],
            ),
          ),
          ...leagueMatches.map((m) => _buildMatchRow(m)),
        ],
      ),
    );
  }

  Widget _buildMatchRow(dynamic m) {
    // ... نفس المنطق مع تعديل الألوان إلى الأزرق
    final status = (m['status'] ?? 'NS').toString().toUpperCase();
    final isLive = _isMatchLive(m);
    final localTime = _getLocalMatchTime(m);
    final channel = m['channel']?.toString() ?? '';
    final commentator = m['commentator']?.toString() ?? '';
    final stadium = m['stadium']?.toString() ?? '';
    final pulse = DateTime.now().second % 2 == 0;
    final minStr = _computeLiveMinute(m);

    final meta = <String>[
      if (channel.isNotEmpty) '📺 $channel',
      if (commentator.isNotEmpty) '🎙️ $commentator',
      if (stadium.isNotEmpty) '🏟️ $stadium',
    ];

    return InkWell(
      onTap: () => _openMatchDetailsSheet(m),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: borderColor, width: 0.6)),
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
                              color: widget.isDark ? Colors.white : textDark),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _teamLogo(m['homeLogo']?.toString()),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isLive ? Colors.redAccent : borderColor,
                    ),
                  ),
                  child: Column(
                    children: [
                      if (!isLive && status == 'NS')
                        Text(localTime,
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: widget.isDark ? Colors.white : textDark))
                      else
                        Text(
                          '${m['scoreHome'] ?? 0} - ${m['scoreAway'] ?? 0}',
                          style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: widget.isDark ? Colors.white : textDark),
                        ),
                      const SizedBox(height: 2),
                      if (isLive)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'مباشر \( {minStr.isNotEmpty ? minStr : ''} \){pulse ? ' •' : ''}',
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
                            color: status == 'FT' ? textGray : primaryBlue,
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
                              color: widget.isDark ? Colors.white : textDark),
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
                style: TextStyle(fontSize: 11.5, color: textGray),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _teamLogo(String? url) {
    if (url == null || url.isEmpty) {
      return CircleAvatar(
        radius: 13,
        backgroundColor: widget.isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        child: Icon(Icons.shield, size: 15, color: textGray),
      );
    }
    return ClipOval(
      child: Image.network(
        url,
        width: 26,
        height: 26,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => CircleAvatar(
          radius: 13,
          backgroundColor: widget.isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          child: Icon(Icons.shield, size: 15, color: textGray),
        ),
      ),
    );
  }

  // ========== شاشة الترتيب ==========
  Widget _buildStandingsTab() {
    final leagueNames = _standings.keys.toList();
    if (leagueNames.isEmpty) {
      return Center(child: Text('لا تتوفر جداول ترتيب حالياً.', style: TextStyle(color: textGray)));
    }

    final rows = (_standings[_selectedStandingLeague] is List)
        ? (_standings[_selectedStandingLeague] as List)
        : [];

    return RefreshIndicator(
      color: primaryBlue,
      onRefresh: () => _fetchAppData(),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedStandingLeague,
                isExpanded: true,
                dropdownColor: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                items: leagueNames
                    .map((name) => DropdownMenuItem(value: name, child: Text(name)))
                    .toList(),
                onChanged: (val) => setState(() => _selectedStandingLeague = val),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('#')),
                  DataColumn(label: Text('الفريق')),
                  DataColumn(label: Text('لعب')),
                  DataColumn(label: Text('ف')),
                  DataColumn(label: Text('ت')),
                  DataColumn(label: Text('خ')),
                  DataColumn(label: Text('أهداف')),
                  DataColumn(label: Text('نقاط')),
                ],
                rows: rows.map((r) {
                  return DataRow(cells: [
                    DataCell(Text('${r['rank']}')),
                    DataCell(Row(
                      children: [
                        _teamLogo(r['logo']?.toString()),
                        const SizedBox(width: 8),
                        Text(r['team']?.toString() ?? '',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    )),
                    DataCell(Text('${r['played']}')),
                    DataCell(Text('${r['win']}')),
                    DataCell(Text('${r['draw']}')),
                    DataCell(Text('${r['lose']}')),
                    DataCell(Text('\( {r['gf']}: \){r['ga']}')),
                    DataCell(Text('${r['points']}',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: primaryBlue))),
                  ]);
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========== شاشة الهدافين (مطابقة للصورة الأولى) ==========
  Widget _buildScorersTab() {
    final leagueNames = _topScorers.keys.toList();
    if (leagueNames.isEmpty) {
      return Center(child: Text('لا تتوفر بيانات الهدافين حالياً.', style: TextStyle(color: textGray)));
    }

    final rows = (_topScorers[_selectedScorerLeague] is List)
        ? (_topScorers[_selectedScorerLeague] as List)
        : [];

    return RefreshIndicator(
      color: primaryBlue,
      onRefresh: () => _fetchAppData(),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // تبويبات الدوريات
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: leagueNames.map((name) {
                final isSelected = name == _selectedScorerLeague;
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedScorerLeague = name),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? primaryBlue : (widget.isDark ? const Color(0xFF1E293B) : Colors.white),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected ? primaryBlue : borderColor,
                        ),
                      ),
                      child: Text(
                        name,
                        style: TextStyle(
                          color: isSelected ? Colors.white : (widget.isDark ? Colors.white70 : textDark),
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          // قائمة الهدافين
          Container(
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: rows.asMap().entries.map((entry) {
                final index = entry.key;
                final r = entry.value;
                final isLast = index == rows.length - 1;

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    border: isLast
                        ? null
                        : Border(bottom: BorderSide(color: borderColor, width: 0.7)),
                  ),
                  child: Row(
                    children: [
                      // شارة الأهداف (يسار)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: softBlue,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${r['goals']} هدف',
                          style: TextStyle(
                            color: primaryBlue,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // الاسم والفريق
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              r['player']?.toString() ?? '',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: widget.isDark ? Colors.white : textDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              r['team']?.toString() ?? '',
                              style: TextStyle(
                                color: textGray,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // الترتيب + صورة اللاعب
                      Column(
                        children: [
                          Text(
                            '${r['rank']}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              color: primaryBlue,
                            ),
                          ),
                          const SizedBox(height: 4),
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: softBlue,
                            backgroundImage: (r['photo'] != null && r['photo'].toString().isNotEmpty)
                                ? NetworkImage(r['photo'].toString())
                                : null,
                            child: (r['photo'] == null || r['photo'].toString().isEmpty)
                                ? Icon(Icons.person, color: primaryBlue, size: 20)
                                : null,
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

  // ========== شاشة الأخبار ==========
  Widget _buildNewsTab() {
    if (_news.isEmpty) {
      return Center(child: Text('لا توجد أخبار منشورة حالياً.', style: TextStyle(color: textGray)));
    }

    return RefreshIndicator(
      color: primaryBlue,
      onRefresh: () => _fetchAppData(),
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _news.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, idx) {
          final item = _news[idx];
          final newsId = (item['id'] ?? idx).toString();
          final img = _resolveNewsImage(item);
          final commentsCount =
              (item['comments'] is List ? (item['comments'] as List).length : 0) +
                  (_localNewsComments[newsId]?.length ?? 0);

          return InkWell(
            onTap: () => _openNewsDetailsSheet(item, idx),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  )
                ],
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
                          style: TextStyle(
                            color: primaryBlue,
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
                              color: widget.isDark ? Colors.white : textDark),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '📅 ${item['date'] ?? ''}',
                              style: TextStyle(color: textGray, fontSize: 12),
                            ),
                            Text(
                              '💬 $commentsCount • اقرأ التفاصيل ›',
                              style: TextStyle(
                                color: primaryBlue,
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

  // ========== دوال الشيتات (تفاصيل المباراة والأخبار) ==========
  // احتفظ بالكود الأصلي مع استبدال كل Color(0xFF22C55E) بـ primaryBlue
  // و Color(0xFF1E293B) حسب الوضع الداكن/الفاتح

  void _openMatchDetailsSheet(dynamic m) async {
    await _fetchSingleMatchDetails(m);
    if (!mounted) return;
    setState(() {});

    final d = m['details'] ?? {};
    final events = d['events'] is List ? d['events'] as List : [];
    final stats = d['stats'] is List ? d['stats'] as List : [];
    final lineups = d['lineups'] ?? {};
    final homeStarters = lineups['home'] is List ? lineups['home'] as List : [];
    final awayStarters = lineups['away'] is List ? lineups['away'] as List : [];
    final isLive = _isMatchLive(m);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => Directionality(
          textDirection: TextDirection.rtl,
          child: ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Text(
                '🏆 ${m['league'] ?? ''}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: primaryBlue,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              // ... باقي محتوى الشيت كما هو مع تغيير الألوان الخضراء إلى primaryBlue
            ],
          ),
        ),
      ),
    );
  }

  void _openNewsDetailsSheet(dynamic item, int idx) {
    // نفس الفكرة: غيّر الألوان الخضراء إلى primaryBlue
    // والكود الأصلي يعمل
  }
}
