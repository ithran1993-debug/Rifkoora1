import 'dart:async';
import 'dart:convert';
import 'dart:core';
import 'dart:core' as core;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'ad_service.dart';

const core.Map<String, String> kImageHeaders = {
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
  'Referer': 'https://www.365scores.com/',
};

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RifGoalApp());
  AdService.init();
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

  static const Color primaryBlue = Color(0xFF2563EB);
  static const Color lightBlue = Color(0xFF3B82F6);
  static const Color softBlue = Color(0xFFDBEAFE);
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

  core.Map<String, dynamic> _settings = {'siteTitle': 'RifKoora', 'announcement': ''};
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
    if (raw.startsWith('/')) return '$baseUrl${raw.substring(1)}';
    if (!raw.startsWith('http')) return '$baseUrl$raw';
    return raw;
  }

  Future<void> _pollLiveMatchesFrom365() async {
    final todayIso = _toLocalIsoDate(DateTime.now());
    final hasToday = _matches.any(
      (m) => m is core.Map && _getLocalMatchDate(m) == todayIso,
    );
    if (!hasToday) return;

    try {
      final parts = todayIso.split('-');
      final dateParam = '${parts[2]}/${parts[1]}/${parts[0]}';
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

      final referee = g['officials'] is List && (g['officials'] as List).isNotEmpty
          ? ((g['officials'] as List).first['name']?.toString() ?? '')
          : '';
      final roundName = g['roundName']?.toString() ?? '';

      final membersList = g['members'] is List ? g['members'] as List : [];
      final core.Map<dynamic, core.Map<String, dynamic>> membersMap = {};
      for (final mem in membersList) {
        if (mem is core.Map && mem['id'] != null) {
          membersMap[mem['id']] = core.Map<String, dynamic>.from(mem);
        }
      }

      final rawEvents = g['events'] is List ? g['events'] as List : [];
      final Set<dynamic> scorersIds = {};
      final mappedEvents = rawEvents.map((e) {
        final typeName = (e['eventType']?['name'] ?? '').toString();
        final typeId = (e['eventType']?['id'] as num?)?.toInt() ?? 0;
        final isRed = typeId == 3 || typeName.contains('حمراء') || typeName.toLowerCase().contains('red');
        final isCard = isRed || typeId == 2 || typeName.contains('بطاقة') || typeName.toLowerCase().contains('card');
        final isSub = typeId == 1000 || typeName.contains('تبديل') || typeName.toLowerCase().contains('sub');
        final pId = e['playerId'];
        final pName = membersMap[pId]?['name']?.toString() ?? (e['playerName']?.toString() ?? '');
        if (!isCard && !isSub && pId != null) {
          scorersIds.add(pId);
        }
        return {
          'time': e['gameTimeDisplay'] ?? "${e['gameTime'] ?? ''}'",
          'type': isSub ? 'sub' : (isCard ? (isRed ? 'red_card' : 'yellow_card') : 'goal'),
          'player': pName,
          'playerId': pId,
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

      core.Map<String, dynamic> parseLineupData(dynamic comp) {
        final lineupObj = comp?['lineups'] is core.Map ? comp['lineups'] as core.Map : {};
        final formation = lineupObj['formation']?.toString() ?? '';
        final members = lineupObj['members'] is List ? lineupObj['members'] as List : [];

        final starters = <core.Map<String, dynamic>>[];
        final bench = <core.Map<String, dynamic>>[];
        core.Map<String, dynamic>? coach;

        for (final p in members) {
          if (p is! core.Map) continue;
          final pid = p['id'];
          final info = membersMap[pid] ?? {};
          final pName = info['name']?.toString() ?? (p['name']?.toString() ?? '');
          final jersey = p['jerseyNumber']?.toString() ?? (info['jerseyNumber']?.toString() ?? '');
          final rating = p['ranking']?.toString() ?? p['rating']?.toString() ?? '';
          final pos = p['position'] is core.Map
              ? (p['position']['id'] as num?)?.toInt() ?? 0
              : (p['position'] as num?)?.toInt() ?? 0;
          final pitchPos = p['pitchPosition'] is core.Map ? p['pitchPosition'] : null;

          final athleteId = p['athleteId'] ?? info['athleteId'] ?? pid;
          final directImg = (p['image'] ?? info['image'] ?? p['photo'] ?? info['photo'] ?? '').toString().trim();
          final photoUrl = directImg.isNotEmpty
              ? directImg
              : (athleteId != null
                  ? 'https://imagecache.365scores.com/image/upload/f_png,w_120,h_120,c_limit,q_auto:eco,dpr_2,d_Athletes:default.png,r_max,c_thumb,g_face,z_0.65/Athletes/$athleteId'
                  : '');

          final item = <String, dynamic>{
            'id': pid,
            'number': jersey,
            'name': pName,
            'rating': rating,
            'position': pos,
            'pitchX': pitchPos?['x'],
            'pitchY': pitchPos?['y'],
            'photo': photoUrl,
            'hasGoal': scorersIds.contains(pid),
          };

          final status = (p['status'] as num?)?.toInt() ?? 0;
          if (status == 1) {
            starters.add(item);
          } else if (status == 2) {
            bench.add(item);
          } else if (status == 3 || pos == 5) {
            coach = item;
          }
        }

        return {
          'formation': formation,
          'starters': starters,
          'bench': bench,
          'coach': coach,
        };
      }

      final rawH2h = json['h2h']?['games'] is List
          ? json['h2h']['games'] as List
          : (g['h2hGames'] is List ? g['h2hGames'] as List : []);
      final mappedH2h = rawH2h.take(6).map((hg) {
        final hc = hg['homeCompetitor'] ?? {};
        final ac = hg['awayCompetitor'] ?? {};
        return {
          'home': hc['name'] ?? '',
          'away': ac['name'] ?? '',
          'scoreHome': hc['score'] ?? 0,
          'scoreAway': ac['score'] ?? 0,
          'date': (hg['startTime'] ?? '').toString().split('T').first,
        };
      }).toList();

      m['details'] = {
        'stadium': venue,
        'referee': referee,
        'round': roundName,
        'events': mappedEvents,
        'stats': mappedStats,
        'h2h': mappedH2h,
        'lineups': {
          'home': parseLineupData(homeComp),
          'away': parseLineupData(awayComp),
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
      final uri = Uri.parse('$dataUrl?t=${DateTime.now().millisecondsSinceEpoch}');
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
                  secondary: const Icon(Icons.dark_mode, color: primaryBlue),
                  title: const Text('الوضع الليلي الداكن',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  value: widget.isDark,
                  onChanged: (val) {
                    widget.onThemeChanged(val);
                    setSheetState(() {});
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.refresh, color: primaryBlue),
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
                  trailing: Text('RifKoora 4.3 Pro',
                      style: TextStyle(color: Colors.grey)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // أيقونة التطبيق في الشريط العلوي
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
            child: const Icon(Icons.sports_soccer,
                color: Colors.white, size: 20),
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
      backgroundColor: widget.isDark ? const Color(0xFF0B1120) : pageBg,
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
                color: widget.isDark ? Colors.white : textDark,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: softBlue,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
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
            icon: Icon(Icons.settings,
                color: widget.isDark ? Colors.white70 : textGray),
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
                    child: CircularProgressIndicator(color: primaryBlue),
                  )
                : _errorMsg != null && _matches.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_errorMsg!, style: const TextStyle(color: textGray)),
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
        selectedItemColor: primaryBlue,
        unselectedItemColor: textGray,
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
                      ? primaryBlue
                      : (widget.isDark
                          ? const Color(0xFF1E293B)
                          : Colors.white),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? primaryBlue : borderColor,
                  ),
                ),
                child: Text(
                  name,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : (widget.isDark ? Colors.white70 : textDark),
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
    final Set<String> allNamesSet = {};
    final core.Map<String, String> leagueLogos = {};

    for (final l in _leagues) {
      if (l is core.Map && l['name'] != null) {
        final name = l['name'].toString();
        allNamesSet.add(name);
        if (l['logo'] != null && l['logo'].toString().isNotEmpty) {
          leagueLogos[name] = l['logo'].toString();
        }
      }
    }
    for (final k in _standings.keys) {
      allNamesSet.add(k);
    }
    for (final m in _matches) {
      if (m is core.Map && m['league'] != null) {
        allNamesSet.add(m['league'].toString());
      }
    }

    final core.Map<String, int> orderMap = {};
    for (final l in _leagues) {
      if (l is core.Map && l['name'] != null) {
        orderMap[l['name'].toString()] = (l['order'] as num?)?.toInt() ?? 99;
      }
    }

    final leagueList = allNamesSet.toList()
      ..sort((a, b) => (orderMap[a] ?? 99).compareTo(orderMap[b] ?? 99));

    if (leagueList.isEmpty) {
      return const Center(
        child: Text('لا تتوفر بطولات حالياً.', style: TextStyle(color: textGray)),
      );
    }

    return RefreshIndicator(
      color: primaryBlue,
      onRefresh: () => _fetchAppData(),
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: leagueList.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, idx) {
          final name = leagueList[idx];
          final logo = leagueLogos[name];
          final hasStanding = _standings.containsKey(name);
          final hasScorers = _topScorers.containsKey(name);
          final matchesCount = _matches
              .where((m) => m is core.Map && m['league']?.toString() == name)
              .length;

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
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: softBlue,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: (logo != null && logo.isNotEmpty)
                        ? Padding(
                            padding: const EdgeInsets.all(6),
                            child: Image.network(
                              logo,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.emoji_events,
                                color: primaryBlue,
                                size: 22,
                              ),
                            ),
                          )
                        : const Icon(
                            Icons.emoji_events,
                            color: primaryBlue,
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
                            color: widget.isDark ? Colors.white : textDark,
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
                                  color: softBlue,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'الترتيب متاح',
                                  style: TextStyle(
                                    color: primaryBlue,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            if (matchesCount > 0)
                              Text(
                                '$matchesCount مباراة مجدولة',
                                style: const TextStyle(
                                  color: textGray,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: textGray),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMatchesTab() {
    final liveMatches = _matches
        .where((m) => m is core.Map && _isMatchLive(m))
        .toList();
    final displayedMatches = _liveOnly
        ? liveMatches
        : _matches
            .where((m) =>
                m is core.Map && _getLocalMatchDate(m) == _selectedLocalDate)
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
                    : '📅 $_selectedLocalDate (${displayedMatches.length})',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: widget.isDark ? Colors.white : textDark),
              ),
              InkWell(
                onTap: () => setState(() => _liveOnly = !_liveOnly),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _liveOnly
                        ? Colors.red.withOpacity(0.12)
                        : (widget.isDark
                            ? const Color(0xFF1E293B)
                            : Colors.white),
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
              child: const Center(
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
          final count = _matches
              .where((m) => m is core.Map && _getLocalMatchDate(m) == iso)
              .length;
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
                    ? primaryBlue
                    : (widget.isDark ? const Color(0xFF1E293B) : Colors.white),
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
                          color: isSelected
                              ? Colors.white
                              : (widget.isDark ? Colors.white : textDark))),
                  Text(iso.substring(5),
                      style: TextStyle(
                          fontSize: 11,
                          color: isSelected ? Colors.white70 : textGray)),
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
                        color: widget.isDark ? Colors.white : textDark)),
                Text('${leagueMatches.length}',
                    style: const TextStyle(color: textGray, fontSize: 12)),
              ],
            ),
          ),
          ...leagueMatches.map((m) => _buildMatchRow(m)),
        ],
      ),
    );
  }

  Widget _buildMatchRow(dynamic m) {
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
      onTap: () => _openMatchDetailsScreen(m),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: const BoxDecoration(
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: widget.isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF8FAFC),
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
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'مباشر ${minStr.isNotEmpty ? minStr : ''}${pulse ? ' •' : ''}',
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
                style: const TextStyle(fontSize: 11.5, color: textGray),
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
        child: Icon(Icons.shield, size: size * 0.58, color: textGray),
      );
    }
    return ClipOval(
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.contain,
        headers: kImageHeaders,
        errorBuilder: (_, __, ___) => CircleAvatar(
          radius: size / 2,
          backgroundColor:
              widget.isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          child: Icon(Icons.shield, size: size * 0.58, color: textGray),
        ),
      ),
    );
  }

  Widget _buildStandingsTab() {
    final leagueNames = _standings.keys.toList();
    if (leagueNames.isEmpty) {
      return const Center(
          child: Text('لا تتوفر جداول ترتيب حالياً.',
              style: TextStyle(color: textGray)));
    }

    final rows = (_standings[_selectedStandingLeague] is List)
        ? (_standings[_selectedStandingLeague] as List)
        : [];

    final headerColor = widget.isDark
        ? const Color(0xFF273549)
        : const Color(0xFFF1F5F9);

    return RefreshIndicator(
      color: primaryBlue,
      onRefresh: () => _fetchAppData(),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _buildLeaguesHorizontalBar(
            leagueNames: leagueNames,
            selectedLeague: _selectedStandingLeague,
            onSelect: (name) => setState(() => _selectedStandingLeague = name),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor),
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
                              color: textGray),
                        ),
                      ),
                      const Expanded(
                        flex: 5,
                        child: Text(
                          'الفريق',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: textGray),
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
                              color: textGray),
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
                              color: primaryBlue),
                        ),
                      ),
                    ],
                  ),
                ),
                ...rows.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final r = entry.value;
                  final isLast = idx == rows.length - 1;
                  final rank = r['rank'] ?? (idx + 1);

                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    decoration: BoxDecoration(
                      border: isLast
                          ? null
                          : const Border(
                              bottom:
                                  BorderSide(color: borderColor, width: 0.6)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            decoration: BoxDecoration(
                              color: (rank is num && rank <= 4)
                                  ? softBlue
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '$rank',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                                color: (rank is num && rank <= 4)
                                    ? primaryBlue
                                    : (widget.isDark
                                        ? Colors.white70
                                        : textDark),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 5,
                          child: Row(
                            children: [
                              const SizedBox(width: 4),
                              _teamLogo(r['logo']?.toString(), size: 20),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  r['team']?.toString() ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                    color:
                                        widget.isDark ? Colors.white : textDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _statValueCell('${r['played'] ?? 0}'),
                        _statValueCell('${r['win'] ?? 0}'),
                        _statValueCell('${r['draw'] ?? 0}'),
                        _statValueCell('${r['lose'] ?? 0}'),
                        SizedBox(
                          width: 38,
                          child: Text(
                            '${r['gf'] ?? 0}:${r['ga'] ?? 0}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 11, color: textGray),
                          ),
                        ),
                        SizedBox(
                          width: 32,
                          child: Text(
                            '${r['points'] ?? 0}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: primaryBlue,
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
          color: textGray,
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
          color: widget.isDark ? Colors.white70 : textDark,
        ),
      ),
    );
  }

  Widget _buildScorersTab() {
    final leagueNames = _topScorers.keys.toList();
    if (leagueNames.isEmpty) {
      return const Center(
          child: Text('لا تتوفر بيانات الهدافين حالياً.',
              style: TextStyle(color: textGray)));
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
          _buildLeaguesHorizontalBar(
            leagueNames: leagueNames,
            selectedLeague: _selectedScorerLeague,
            onSelect: (name) => setState(() => _selectedScorerLeague = name),
          ),
          const SizedBox(height: 16),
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
                final photo = (r['photo'] ?? '').toString();

                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    border: isLast
                        ? null
                        : const Border(
                            bottom: BorderSide(color: borderColor, width: 0.7)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: softBlue,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${r['goals']} هدف',
                          style: const TextStyle(
                            color: primaryBlue,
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
                              style: const TextStyle(
                                color: textGray,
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
                            '${r['rank']}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              color: primaryBlue,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ClipOval(
                            child: Container(
                              width: 36,
                              height: 36,
                              color: softBlue,
                              child: photo.isNotEmpty
                                  ? Image.network(
                                      photo,
                                      fit: BoxFit.cover,
                                      headers: kImageHeaders,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.person,
                                        color: primaryBlue,
                                        size: 20,
                                      ),
                                    )
                                  : const Icon(Icons.person,
                                      color: primaryBlue, size: 20),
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
              style: TextStyle(color: textGray)));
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
          final commentsCount = (item['comments'] is List
                  ? (item['comments'] as List).length
                  : 0) +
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
                          style: const TextStyle(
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
                              style: const TextStyle(
                                  color: textGray, fontSize: 12),
                            ),
                            Text(
                              '💬 $commentsCount • اقرأ التفاصيل ›',
                              style: const TextStyle(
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

  void _openMatchDetailsScreen(dynamic m) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MatchDetailsPage(
          match: m,
          isDark: widget.isDark,
          isLive: _isMatchLive(m),
          liveMinute: _computeLiveMinute(m),
          localTime: _getLocalMatchTime(m),
          leagueStandings: _standings[m['league']?.toString() ?? ''] is List
              ? (_standings[m['league']?.toString() ?? ''] as List)
              : [],
          onLoadDetails: () => _fetchSingleMatchDetails(m),
        ),
      ),
    );
  }

  void _openNewsDetailsSheet(dynamic item, int idx) {
    final newsId = (item['id'] ?? idx).toString();
    final img = _resolveNewsImage(item);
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
          final allComments = [
            ...(item['comments'] is List ? item['comments'] as List : []),
            ...(_localNewsComments[newsId] ?? []),
          ];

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
                      item['title']?.toString() ?? '',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      (item['content'] ?? item['summary'] ?? '').toString(),
                      style: const TextStyle(fontSize: 14, height: 1.6),
                    ),
                    const Divider(height: 28),
                    Text('💬 التعليقات (${allComments.length})',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    ...allComments.map((c) => Container(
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
                              Text(c['author']?.toString() ?? 'زائر',
                                  style: const TextStyle(
                                      color: primaryBlue,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12)),
                              const SizedBox(height: 4),
                              Text(c['text']?.toString() ?? ''),
                            ],
                          ),
                        )),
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
                              backgroundColor: primaryBlue),
                          onPressed: () {
                            final txt = commentCtrl.text.trim();
                            if (txt.isEmpty) return;
                            _localNewsComments.putIfAbsent(newsId, () => []).add({
                              'author': 'متابع RifKoora',
                              'text': txt,
                            });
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

// =========================================================================
// صفحة تفاصيل المباراة الاحترافية + الملعب التكتيكي (مطابقة لتصميم الموقع)
// =========================================================================
class MatchDetailsPage extends StatefulWidget {
  final dynamic match;
  final bool isDark;
  final bool isLive;
  final String liveMinute;
  final String localTime;
  final List<dynamic> leagueStandings;
  final Future<void> Function() onLoadDetails;

  const MatchDetailsPage({
    super.key,
    required this.match,
    required this.isDark,
    required this.isLive,
    required this.liveMinute,
    required this.localTime,
    required this.leagueStandings,
    required this.onLoadDetails,
  });

  @override
  State<MatchDetailsPage> createState() => _MatchDetailsPageState();
}

class _MatchDetailsPageState extends State<MatchDetailsPage> {
  static const Color primaryBlue = Color(0xFF2563EB);
  static const Color borderColor = Color(0xFFE2E8F0);
  static const Color textDark = Color(0xFF1E293B);
  static const Color textGray = Color(0xFF64748B);

  int _subTabIndex = 0;
  bool _selectedHomeLineup = true;
  bool _loadingDetails = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await widget.onLoadDetails();
    if (!mounted) return;
    setState(() => _loadingDetails = false);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final d = m['details'] is core.Map ? m['details'] as core.Map : {};
    final events = d['events'] is List ? d['events'] as List : [];
    final goalsList = events.where((e) => e['type'] == 'goal').toList();
    final status = (m['status'] ?? 'NS').toString().toUpperCase();

    final tabs = [
      'الأحداث',
      'التفاصيل',
      'التشكيلة',
      'الإحصائيات',
      'المواجهات',
      'الترتيب',
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor:
            widget.isDark ? const Color(0xFF0B1120) : const Color(0xFFF5F7FA),
        body: SafeArea(
          child: Column(
            children: [
              Container(
                color: const Color(0xFF121518),
                padding: const EdgeInsets.only(top: 8, left: 12, right: 12),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back,
                              color: Colors.white),
                          onPressed: () => Navigator.pop(context),
                        ),
                        Expanded(
                          child: Text(
                            m['league']?.toString() ?? '',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              _bigLogo(m['homeLogo']?.toString()),
                              const SizedBox(height: 8),
                              Text(
                                m['home']?.toString() ?? '',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          children: [
                            Text(
                              (!widget.isLive && status == 'NS')
                                  ? widget.localTime
                                  : '${m['scoreHome'] ?? 0} - ${m['scoreAway'] ?? 0}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 28,
                                letterSpacing: 1.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 3),
                              decoration: BoxDecoration(
                                color: widget.isLive
                                    ? const Color(0xFF451419)
                                    : Colors.white12,
                                borderRadius: BorderRadius.circular(14),
                                border: widget.isLive
                                    ? Border.all(
                                        color: Colors.redAccent.withOpacity(0.5))
                                    : null,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (widget.isLive) ...[
                                    const Icon(Icons.circle,
                                        size: 8, color: Colors.redAccent),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    widget.isLive
                                        ? (widget.liveMinute.isNotEmpty
                                            ? widget.liveMinute
                                            : 'مباشر')
                                        : (status == 'FT' ? 'انتهت' : 'لم تبدأ'),
                                    style: TextStyle(
                                      color: widget.isLive
                                          ? Colors.redAccent
                                          : Colors.white70,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              _bigLogo(m['awayLogo']?.toString()),
                              const SizedBox(height: 8),
                              Text(
                                m['away']?.toString() ?? '',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (goalsList.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Divider(color: Colors.white12, height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: goalsList
                                    .where((g) => g['isHome'] == true)
                                    .map((g) => Text(
                                          "${g['player']} ${g['time']}",
                                          style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11.5),
                                        ))
                                    .toList(),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: Icon(Icons.sports_soccer,
                                  size: 14, color: Colors.white54),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: goalsList
                                    .where((g) => g['isHome'] != true)
                                    .map((g) => Text(
                                          "${g['player']} ${g['time']}",
                                          style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11.5),
                                        ))
                                    .toList(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else
                      const SizedBox(height: 14),

                    SizedBox(
                      height: 42,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: tabs.length,
                        itemBuilder: (ctx, i) {
                          final active = _subTabIndex == i;
                          return GestureDetector(
                            onTap: () => setState(() => _subTabIndex = i),
                            child: Container(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: active
                                        ? Colors.white
                                        : Colors.transparent,
                                    width: 2.5,
                                  ),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                tabs[i],
                                style: TextStyle(
                                  color: active ? Colors.white : Colors.white54,
                                  fontWeight: active
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: _loadingDetails
                    ? const Center(
                        child: CircularProgressIndicator(color: primaryBlue))
                    : _buildSubTabBody(d),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bigLogo(String? url) {
    if (url == null || url.isEmpty) {
      return const CircleAvatar(
        radius: 26,
        backgroundColor: Colors.white12,
        child: Icon(Icons.shield, color: Colors.white54, size: 28),
      );
    }
    return Image.network(
      url,
      width: 52,
      height: 52,
      fit: BoxFit.contain,
      headers: kImageHeaders,
      errorBuilder: (_, __, ___) => const CircleAvatar(
        radius: 26,
        backgroundColor: Colors.white12,
        child: Icon(Icons.shield, color: Colors.white54, size: 28),
      ),
    );
  }

  Widget _playerAvatar(String? url, {double radius = 20, double iconSize = 22}) {
    final cleanUrl = (url ?? '').trim();
    return ClipOval(
      child: Container(
        width: radius * 2,
        height: radius * 2,
        color: const Color(0xFFE2E8F0),
        child: cleanUrl.isNotEmpty
            ? Image.network(
                cleanUrl,
                fit: BoxFit.cover,
                headers: kImageHeaders,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.person,
                  color: const Color(0xFF475569),
                  size: iconSize,
                ),
              )
            : Icon(
                Icons.person,
                color: const Color(0xFF475569),
                size: iconSize,
              ),
      ),
    );
  }

  Widget _buildSubTabBody(core.Map d) {
    switch (_subTabIndex) {
      case 0:
        return _buildEventsView(d);
      case 1:
        return _buildMatchInfoView(d);
      case 2:
        return _buildTacticalLineupView(d);
      case 3:
        return _buildStatsView(d);
      case 4:
        return _buildH2HView(d);
      case 5:
        return _buildMiniStandingsView();
      default:
        return _buildEventsView(d);
    }
  }

  Widget _buildEventsView(core.Map d) {
    final events = d['events'] is List ? d['events'] as List : [];
    if (events.isEmpty) {
      return const Center(
        child: Text('لا توجد أحداث مسجلة لهذه المباراة حتى الآن.',
            style: TextStyle(color: textGray)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: events.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final e = events[idx];
        final isHome = e['isHome'] == true;
        final type = e['type']?.toString() ?? 'goal';
        final icon = type == 'goal'
            ? '⚽'
            : (type == 'red_card'
                ? '🟥'
                : (type == 'sub' ? '🔄' : '🟨'));

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Expanded(
                child: isHome
                    ? Text(
                        '${e['player']} (${e['time']})',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13),
                      )
                    : const SizedBox.shrink(),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: widget.isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF1F5F9),
                  shape: BoxShape.circle,
                ),
                child: Text(icon, style: const TextStyle(fontSize: 14)),
              ),
              Expanded(
                child: !isHome
                    ? Text(
                        '(${e['time']}) ${e['player']}',
                        textAlign: TextAlign.left,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMatchInfoView(core.Map d) {
    final m = widget.match;
    final items = <core.Map<String, String>>[
      {'label': '🏆 البطولة', 'value': m['league']?.toString() ?? '-'},
      if ((d['round'] ?? '').toString().isNotEmpty)
        {'label': '📌 الجولة', 'value': d['round'].toString()},
      {'label': '📅 التاريخ', 'value': m['date']?.toString() ?? '-'},
      {'label': '⏰ التوقيت', 'value': widget.localTime},
      if ((d['stadium'] ?? m['stadium'] ?? '').toString().isNotEmpty)
        {
          'label': '🏟️ الملعب',
          'value': (d['stadium'] ?? m['stadium']).toString()
        },
      if ((m['channel'] ?? '').toString().isNotEmpty)
        {'label': '📺 القناة الناقلة', 'value': m['channel'].toString()},
      if ((m['commentator'] ?? '').toString().isNotEmpty)
        {'label': '🎙️ المعلق', 'value': m['commentator'].toString()},
      if ((d['referee'] ?? '').toString().isNotEmpty)
        {'label': '🏁 حكم المباراة', 'value': d['referee'].toString()},
    ];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            children: items.asMap().entries.map((entry) {
              final isLast = entry.key == items.length - 1;
              final row = entry.value;
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                decoration: BoxDecoration(
                  border: isLast
                      ? null
                      : const Border(
                          bottom: BorderSide(color: borderColor, width: 0.6)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(row['label']!,
                        style: const TextStyle(
                            color: textGray, fontWeight: FontWeight.bold)),
                    Flexible(
                      child: Text(
                        row['value']!,
                        textAlign: TextAlign.left,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: widget.isDark ? Colors.white : textDark,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildTacticalLineupView(core.Map d) {
    final lineups = d['lineups'] is core.Map ? d['lineups'] as core.Map : {};
    final teamData =
        _selectedHomeLineup ? (lineups['home'] ?? {}) : (lineups['away'] ?? {});
    final starters =
        teamData['starters'] is List ? teamData['starters'] as List : [];
    final bench = teamData['bench'] is List ? teamData['bench'] as List : [];
    final coach = teamData['coach'] is core.Map ? teamData['coach'] : null;
    final formation = teamData['formation']?.toString() ?? '';

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(25),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedHomeLineup = true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _selectedHomeLineup
                          ? const Color(0xFF0EA5E9)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      widget.match['home']?.toString() ?? 'المضيف',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _selectedHomeLineup ? Colors.white : textGray,
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedHomeLineup = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: !_selectedHomeLineup
                          ? const Color(0xFF0EA5E9)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      widget.match['away']?.toString() ?? 'الضيف',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: !_selectedHomeLineup ? Colors.white : textGray,
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (starters.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            child: const Center(
              child: Text(
                'لم تُعلن التشكيلة الرسمية لهذه المباراة بعد.',
                style: TextStyle(color: textGray),
              ),
            ),
          )
        else ...[
          _buildPitchWidget(starters, formation),
          const SizedBox(height: 14),

          if (coach != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  _playerAvatar(coach['photo']?.toString(), radius: 22),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('المدرب',
                          style: TextStyle(color: textGray, fontSize: 12)),
                      const SizedBox(height: 2),
                      Text(
                        coach['name']?.toString() ?? '',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                          color: widget.isDark ? Colors.white : textDark,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          if (bench.isNotEmpty) ...[
            Text(
              'دكة البدلاء (${bench.length})',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: widget.isDark ? Colors.white : textDark,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: bench.asMap().entries.map((entry) {
                  final isLast = entry.key == bench.length - 1;
                  final b = entry.value;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      border: isLast
                          ? null
                          : const Border(
                              bottom:
                                  BorderSide(color: borderColor, width: 0.6)),
                    ),
                    child: Row(
                      children: [
                        _playerAvatar(b['photo']?.toString(),
                            radius: 18, iconSize: 18),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 26,
                          child: Text(
                            '${b['number']}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            b['name']?.toString() ?? '',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: widget.isDark ? Colors.white : textDark,
                            ),
                          ),
                        ),
                        if ((b['rating'] ?? '').toString().isNotEmpty)
                          _ratingBadge(b['rating'].toString()),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildPitchWidget(List<dynamic> starters, String formation) {
    final rows = _groupPlayersIntoRows(starters, formation);

    return Container(
      height: 440,
      decoration: BoxDecoration(
        color: const Color(0xFF3B7A57),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _FootballPitchPainter()),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: rows.map((rowPlayers) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: rowPlayers
                      .map((p) => Expanded(child: _buildPlayerNode(p)))
                      .toList(),
                );
              }).toList(),
            ),
          ),
          if (formation.isNotEmpty)
            Positioned(
              bottom: 12,
              right: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  formation,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<List<dynamic>> _groupPlayersIntoRows(
      List<dynamic> starters, String formation) {
    final hasCoords =
        starters.every((p) => p['pitchY'] != null && p['pitchX'] != null);
    if (hasCoords) {
      final sorted = List<dynamic>.from(starters)
        ..sort((a, b) =>
            ((b['pitchY'] as num?) ?? 0).compareTo((a['pitchY'] as num?) ?? 0));
      final grouped = <List<dynamic>>[];
      for (final p in sorted) {
        final y = (p['pitchY'] as num).toDouble();
        if (grouped.isEmpty ||
            ((grouped.last.first['pitchY'] as num).toDouble() - y).abs() > 12) {
          grouped.add([p]);
        } else {
          grouped.last.add(p);
        }
      }
      for (final r in grouped) {
        r.sort((a, b) =>
            ((a['pitchX'] as num?) ?? 0).compareTo((b['pitchX'] as num?) ?? 0));
      }
      return grouped;
    }

    final parts = formation
        .split('-')
        .map((s) => int.tryParse(s.trim()) ?? 0)
        .where((n) => n > 0)
        .toList();
    if (parts.isNotEmpty && starters.length >= 11) {
      final gk = [starters.first];
      final outfield = starters.sublist(1);
      final lines = <List<dynamic>>[gk];
      int cursor = 0;
      for (final count in parts) {
        final end = (cursor + count).clamp(0, outfield.length);
        lines.add(outfield.sublist(cursor, end));
        cursor = end;
      }
      return lines.reversed.toList();
    }

    if (starters.length >= 11) {
      return [
        starters.sublist(8, 11),
        starters.sublist(5, 8),
        starters.sublist(1, 5),
        [starters[0]],
      ];
    }
    return [starters];
  }

  Widget _buildPlayerNode(dynamic p) {
    final name = (p['name'] ?? '').toString().trim();
    final shortName = name.split(' ').length > 2
        ? '${name.split(' ').first} ${name.split(' ').last}'
        : name;
    final number = p['number']?.toString() ?? '';
    final rating = p['rating']?.toString() ?? '';
    final photo = p['photo']?.toString() ?? '';
    final hasGoal = p['hasGoal'] == true;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 58,
          height: 46,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: photo.isNotEmpty
                    ? Image.network(
                        photo,
                        fit: BoxFit.cover,
                        headers: kImageHeaders,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.person,
                          color: Color(0xFF475569),
                          size: 26,
                        ),
                      )
                    : const Icon(Icons.person,
                        color: Color(0xFF475569), size: 26),
              ),
              if (number.isNotEmpty)
                Positioned(
                  top: 0,
                  right: 2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.75),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      number,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              if (hasGoal)
                Positioned(
                  top: 10,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.all(1),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Text('⚽', style: TextStyle(fontSize: 10)),
                  ),
                ),
              if (rating.isNotEmpty)
                Positioned(
                  bottom: 0,
                  left: 2,
                  child: _ratingBadge(rating),
                ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          shortName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            shadows: [
              Shadow(color: Colors.black87, blurRadius: 3),
            ],
          ),
        ),
      ],
    );
  }

  Widget _ratingBadge(String ratingStr) {
    final val = double.tryParse(ratingStr) ?? 6.5;
    final badgeColor = val >= 7.0
        ? const Color(0xFF16A34A)
        : (val >= 6.0 ? const Color(0xFFF59E0B) : const Color(0xFFDC2626));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: badgeColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white, width: 1),
      ),
      child: Text(
        ratingStr,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildStatsView(core.Map d) {
    final stats = d['stats'] is List ? d['stats'] as List : [];
    if (stats.isEmpty) {
      return const Center(
        child: Text('لا تتوفر إحصائيات لهذه المباراة حالياً.',
            style: TextStyle(color: textGray)),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: stats.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, idx) {
        final s = stats[idx];
        final hStr = s['home']?.toString() ?? '0';
        final aStr = s['away']?.toString() ?? '0';
        final hNum =
            double.tryParse(hStr.replaceAll('%', '').trim()) ?? 0.0;
        final aNum =
            double.tryParse(aStr.replaceAll('%', '').trim()) ?? 0.0;
        final total = (hNum + aNum) == 0 ? 1.0 : (hNum + aNum);
        final hRatio = (hNum / total).clamp(0.05, 0.95);

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(hStr,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13.5)),
                  Text(s['title']?.toString() ?? '',
                      style: const TextStyle(color: textGray, fontSize: 12.5)),
                  Text(aStr,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13.5)),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 7,
                  child: Row(
                    children: [
                      Expanded(
                        flex: (hRatio * 100).round(),
                        child: Container(color: primaryBlue),
                      ),
                      const SizedBox(width: 2),
                      Expanded(
                        flex: ((1 - hRatio) * 100).round(),
                        child: Container(color: const Color(0xFF0EA5E9)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildH2HView(core.Map d) {
    final h2h = d['h2h'] is List ? d['h2h'] as List : [];
    if (h2h.isEmpty) {
      return const Center(
        child: Text('لا تتوفر سجلات مواجهات سابقة حالياً.',
            style: TextStyle(color: textGray)),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: h2h.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final item = h2h[idx];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  item['home']?.toString() ?? '',
                  textAlign: TextAlign.left,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: widget.isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Text(
                      '${item['scoreHome']} - ${item['scoreAway']}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                    Text(
                      item['date']?.toString() ?? '',
                      style: const TextStyle(color: textGray, fontSize: 10),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Text(
                  item['away']?.toString() ?? '',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMiniStandingsView() {
    if (widget.leagueStandings.isEmpty) {
      return const Center(
        child: Text('لا يتوفر جدول ترتيب لهذه البطولة.',
            style: TextStyle(color: textGray)),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            children: widget.leagueStandings.map((r) {
              final isMatchTeam = r['team'] == widget.match['home'] ||
                  r['team'] == widget.match['away'];
              return Container(
                color: isMatchTeam ? primaryBlue.withOpacity(0.08) : null,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text('${r['rank']}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    Expanded(
                      child: Text(
                        r['team']?.toString() ?? '',
                        style: TextStyle(
                          fontWeight: isMatchTeam
                              ? FontWeight.w900
                              : FontWeight.bold,
                          color: isMatchTeam ? primaryBlue : null,
                        ),
                      ),
                    ),
                    Text('لعب ${r['played']}  •  ',
                        style: const TextStyle(color: textGray, fontSize: 12)),
                    Text('${r['points']} نقطة',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, color: primaryBlue)),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class _FootballPitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stripePaint = Paint()..color = const Color(0xFF336D4D);
    const stripeCount = 8;
    final stripeHeight = size.height / stripeCount;
    for (int i = 0; i < stripeCount; i += 2) {
      canvas.drawRect(
        Rect.fromLTWH(0, i * stripeHeight, size.width, stripeHeight),
        stripePaint,
      );
    }

    final linePaint = Paint()
      ..color = Colors.white.withOpacity(0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    const margin = 10.0;
    final fieldRect = Rect.fromLTWH(
      margin,
      margin,
      size.width - margin * 2,
      size.height - margin * 2,
    );
    canvas.drawRect(fieldRect, linePaint);

    final midY = size.height / 2;
    canvas.drawLine(
        Offset(margin, midY), Offset(size.width - margin, midY), linePaint);
    canvas.drawCircle(Offset(size.width / 2, midY), 38, linePaint);

    final boxW = size.width * 0.52;
    final boxH = size.height * 0.14;
    canvas.drawRect(
      Rect.fromLTWH((size.width - boxW) / 2, margin, boxW, boxH),
      linePaint,
    );

    canvas.drawRect(
      Rect.fromLTWH(
          (size.width - boxW) / 2, size.height - margin - boxH, boxW, boxH),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
