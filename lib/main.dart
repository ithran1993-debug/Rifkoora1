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
  bool _isDark = false;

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
      final localParsed = DateTime.tryParse('$d$t:00');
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

      final membersList = g['members'] is List ? g['members'] as List : [];
      final core.Map<dynamic, String> membersMap = {
        for (final mem in membersList)
          if (mem is core.Map && mem['id'] != null)
            mem['id']: (mem['name']?.toString() ?? '')
      
