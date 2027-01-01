import 'dart:async';
import 'package:flutter/material.dart';

import 'api_service.dart';
import 'app_config.dart';
import 'date_selector.dart';
import 'football_translations.dart';

/// شاشة المباريات — مصدر واحد: Worker اللوحة + تحديث 365
/// لا تستخدم MatchService / API-Football / FootballMatch.
class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen>
    with TickerProviderStateMixin {
  DateTime selectedDate = DateTime.now();

  /// مباريات اليوم المحدد (Maps من الـ Worker)
  List<Map<dynamic, dynamic>> matches = [];

  bool isLoading = true;
  String? errorMessage;

  Timer? _refreshTimer;
  int _requestId = 0;

  final Set<String> _collapsedLeagues = {};

  late final AnimationController _pulseController;

  static const Color navy = Color(0xFF37474F);
  static const Color orange = Color(0xFFFF9800);
  static const Color liveColor = Color(0xFFE53935);
  static const Color breakColor = Color(0xFFF57C00);
  static const Color pageBackground = Color(0xFFEBF0F5);
  static const Color cardBackground = Colors.white;
  static const Color textColor = Color(0xFF263238);
  static const Color secondaryText = Color(0xFF78909C);
  static const Color dividerColor = Color(0xFFECEFF1);

  /// أولوية البطولات بالاسم (لوحة التحكم / 365)
  static const Map<String, int> leaguePriorityByName = {
    'دوري أبطال أوروبا': 1,
    'champions league': 1,
    'uefa champions': 1,
    'الدوري الأوروبي': 2,
    'europa league': 2,
    'دوري المؤتمر': 3,
    'conference': 3,
    'الدوري الإنجليزي': 10,
    'premier league': 10,
    'الدوري الإسباني': 11,
    'la liga': 11,
    'الدوري الإيطالي': 12,
    'serie a': 12,
    'الدوري الألماني': 13,
    'bundesliga': 13,
    'الدوري الفرنسي': 14,
    'ligue 1': 14,
    'البطولة المغربية': 30,
    'botola': 30,
    'دوري روشن': 31,
    'saudi': 31,
    'الدوري المصري': 32,
    'egyptian': 32,
    'الدوري القطري': 33,
    'الدوري الإماراتي': 34,
  };

  bool get isDark => Theme.of(context).brightness == Brightness.dark;
  Color get backgroundColor =>
      isDark ? const Color(0xFF0F1115) : pageBackground;
  Color get cardColor => isDark ? const Color(0xFF161B22) : cardBackground;
  Color get mainTextColor => isDark ? const Color(0xFFE6EDF3) : textColor;
  Color get mutedTextColor => isDark ? const Color(0xFF8B949E) : secondaryText;
  Color get lineColor => isDark ? const Color(0xFF30363D) : dividerColor;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    _loadMatches();

    _refreshTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!mounted || isLoading) return;
      _loadMatches(showLoading: false);
    });
  }

  String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int _leagueRank(Map<dynamic, dynamic> m) {
    final name = (m['league'] ?? m['leagueName'] ?? '').toString();
    final lower = name.toLowerCase();
    final byOrder = m['leagueOrder'];
    if (byOrder is int) return byOrder;
    if (byOrder is num) return byOrder.toInt();
    for (final e in leaguePriorityByName.entries) {
      if (lower.contains(e.key.toLowerCase()) || name.contains(e.key)) {
        return e.value;
      }
    }
    return 500;
  }

  String _statusOf(Map<dynamic, dynamic> m) {
    return (m['status'] ?? 'NS').toString().trim().toUpperCase();
  }

  String _effectiveStatus(Map<dynamic, dynamic> m) {
    final raw = _statusOf(m);
    if (raw == 'HT') return 'HT';
    const finished = {
      'FT',
      'AET',
      'PEN',
      'FINISHED',
      'COMPLETE',
      'COMPLETED',
      'FINAL',
      'CLOSED',
      'ENDED',
    };
    if (finished.contains(raw)) return 'FT';

    const live = {
      'LIVE',
      'IN_PLAY',
      'PAUSED',
      '1H',
      '2H',
      'ET',
      'BT',
      'P',
      'PEN_LIVE',
    };
    if (live.contains(raw) || ApiService.isMatchLive(m)) return 'LIVE';

    if (const {'PST', 'CANC', 'SUSP', 'TBD'}.contains(raw)) return raw;

    final dateIso = ApiService.getLocalMatchDate(m, _formatDate(selectedDate));
    final home = m['scoreHome'];
    final away = m['scoreAway'];
    final hasScores = home != null && away != null;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    try {
      final parts = dateIso.split('-');
      if (parts.length == 3) {
        final d = DateTime(
          int.parse(parts[0]),
          int.parse(parts[1]),
          int.parse(parts[2]),
        );
        final isPast = d.isBefore(today);
        if (isPast &&
            raw != 'PST' &&
            raw != 'CANC' &&
            raw != 'SUSP' &&
            raw != 'TBD') {
          if (hasScores) return 'FT';
          final start = ApiService.parseMatchStart(m);
          if (start != null &&
              start.isBefore(now.subtract(const Duration(hours: 2)))) {
            return 'FT';
          }
        }
      }
    } catch (_) {}

    return raw.isEmpty ? 'NS' : raw;
  }

  int _statusWeight(Map<dynamic, dynamic> m) {
    final s = _effectiveStatus(m);
    if (s == 'LIVE') return 0;
    if (s == 'HT') return 1;
    if (s == 'NS' || s == 'TBD') return 2;
    if (s == 'FT') return 3;
    return 4;
  }

  List<Map<dynamic, dynamic>> _sortMatches(
    List<Map<dynamic, dynamic>> list,
  ) {
    final sorted = List<Map<dynamic, dynamic>>.from(list);
    sorted.sort((a, b) {
      final pr = _leagueRank(a).compareTo(_leagueRank(b));
      if (pr != 0) return pr;
      final sa = _statusWeight(a);
      final sb = _statusWeight(b);
      if (sa != sb) return sa.compareTo(sb);
      final ta = ApiService.parseMatchStart(a) ?? DateTime(1970);
      final tb = ApiService.parseMatchStart(b) ?? DateTime(1970);
      return ta.compareTo(tb);
    });
    return sorted;
  }

  Future<void> _loadMatches({bool showLoading = true}) async {
    if (!mounted) return;

    final currentRequestId = ++_requestId;
    final requestedDate = selectedDate;
    final dateIso = _formatDate(requestedDate);

    if (showLoading) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      final data = await ApiService.fetchAppData();
      if (!mounted || currentRequestId != _requestId) return;

      final rawList = data['matches'];
      final all = <Map<dynamic, dynamic>>[];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map) {
            all.add(Map<dynamic, dynamic>.from(item));
          }
        }
      }

      // حدّث النتائج من 365 لنفس اليوم
      await ApiService.pollLiveMatchesFrom365(all, dateIso);

      if (!mounted || currentRequestId != _requestId) return;

      final filtered = all.where((m) {
        final matchDate = ApiService.getLocalMatchDate(m, dateIso);
        return matchDate == dateIso;
      }).toList();

      setState(() {
        matches = _sortMatches(filtered);
        isLoading = false;
        errorMessage = null;
      });
    } catch (error) {
      if (!mounted || currentRequestId != _requestId) return;

      if (!showLoading && matches.isNotEmpty) {
        debugPrint('RIFKOORA REFRESH ERROR: $error');
        return;
      }

      setState(() {
        isLoading = false;
        errorMessage = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openMatchDetails(Map<dynamic, dynamic> match) async {
    // حدّث التفاصيل من 365 قبل الفتح
    await ApiService.fetchSingleMatchDetails(match);
    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => _SimpleMatchDetailsPage(match: match),
      ),
    );

    if (mounted) {
      await _loadMatches(showLoading: false);
    }
  }

  void _toggleLeague(String key) {
    setState(() {
      if (_collapsedLeagues.contains(key)) {
        _collapsedLeagues.remove(key);
      } else {
        _collapsedLeagues.add(key);
      }
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _refreshTimer?.cancel();
    _requestId++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: backgroundColor,
      child: Column(
        children: [
          DateSelector(
            selectedDate: selectedDate,
            onDateSelected: (date) {
              if (date.year == selectedDate.year &&
                  date.month == selectedDate.month &&
                  date.day == selectedDate.day) {
                return;
              }
              setState(() => selectedDate = date);
              _loadMatches();
            },
          ),
          Expanded(child: _buildMatchesContent()),
        ],
      ),
    );
  }

  Widget _buildMatchesContent() {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator(color: orange));
    }

    if (errorMessage != null) {
      return _buildMessage(
        icon: Icons.wifi_off,
        title: 'تعذر تحميل المباريات',
        subtitle: errorMessage!,
        showRetry: true,
      );
    }

    if (matches.isEmpty) {
      return RefreshIndicator(
        color: orange,
        onRefresh: _loadMatches,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 100),
            Icon(Icons.sports_soccer_outlined, size: 65, color: mutedTextColor),
            const SizedBox(height: 16),
            Center(
              child: Text(
                'لا توجد مباريات في هذا اليوم',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: mainTextColor,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'اسحب للأسفل لتحديث النتائج',
                style: TextStyle(color: mutedTextColor),
              ),
            ),
          ],
        ),
      );
    }

    final grouped = <String, List<Map<dynamic, dynamic>>>{};
    final groupOrder = <String>[];

    for (final match in matches) {
      final league = (match['league'] ?? match['leagueName'] ?? 'أخرى').toString();
      final id = (match['competitionId'] ?? match['leagueId'] ?? league).toString();
      final key = '${id}_$league';
      if (!grouped.containsKey(key)) {
        groupOrder.add(key);
        grouped[key] = [];
      }
      grouped[key]!.add(match);
    }

    groupOrder.sort((ka, kb) {
      final ma = grouped[ka]!.first;
      final mb = grouped[kb]!.first;
      final pr = _leagueRank(ma).compareTo(_leagueRank(mb));
      if (pr != 0) return pr;
      final na = (ma['league'] ?? '').toString();
      final nb = (mb['league'] ?? '').toString();
      return na.compareTo(nb);
    });

    return RefreshIndicator(
      color: orange,
      onRefresh: _loadMatches,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 25),
        itemCount: groupOrder.length,
        itemBuilder: (context, index) {
          final key = groupOrder[index];
          return _buildLeagueCard(key, grouped[key]!);
        },
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String subtitle,
    bool showRetry = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 55, color: orange),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: mainTextColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: mutedTextColor, fontSize: 13),
            ),
            if (showRetry) ...[
              const SizedBox(height: 18),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: navy,
                  foregroundColor: Colors.white,
                ),
                onPressed: _loadMatches,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLeagueCard(
    String key,
    List<Map<dynamic, dynamic>> leagueMatches,
  ) {
    if (leagueMatches.isEmpty) return const SizedBox.shrink();

    final rawName =
        (leagueMatches.first['league'] ?? leagueMatches.first['leagueName'] ?? '')
            .toString();
    final leagueName = FootballTranslations.league(rawName);
    final isCollapsed = _collapsedLeagues.contains(key);
    final liveCount =
        leagueMatches.where((m) => _effectiveStatus(m) == 'LIVE').length;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.12 : 0.045),
            blurRadius: 7,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Material(
            color: cardColor,
            child: InkWell(
              onTap: () => _toggleLeague(key),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 33,
                      height: 33,
                      decoration: BoxDecoration(
                        color: orange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.emoji_events_rounded,
                        color: orange,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        leagueName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: mainTextColor,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (liveCount > 0) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: liveColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$liveCount مباشر',
                          style: const TextStyle(
                            color: liveColor,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      '${leagueMatches.length}',
                      style: TextStyle(color: mutedTextColor, fontSize: 11),
                    ),
                    const SizedBox(width: 7),
                    Icon(
                      isCollapsed
                          ? Icons.keyboard_arrow_down
                          : Icons.keyboard_arrow_up,
                      color: orange,
                      size: 22,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!isCollapsed) ...[
            Divider(height: 1, color: lineColor),
            for (int i = 0; i < leagueMatches.length; i++) ...[
              _buildMatchRow(leagueMatches[i]),
              if (i != leagueMatches.length - 1)
                Divider(
                  height: 1,
                  indent: 12,
                  endIndent: 12,
                  color: lineColor,
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildMatchRow(Map<dynamic, dynamic> match) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openMatchDetails(match),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: _buildTeamCell(
                  name: (match['home'] ?? '').toString(),
                  logo: (match['homeLogo'] ?? '').toString(),
                  isHome: true,
                ),
              ),
              SizedBox(width: 92, child: _buildMatchCenter(match)),
              Expanded(
                child: _buildTeamCell(
                  name: (match['away'] ?? '').toString(),
                  logo: (match['awayLogo'] ?? '').toString(),
                  isHome: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTeamCell({
    required String name,
    required String logo,
    required bool isHome,
  }) {
    final translatedName = FootballTranslations.team(name);
    final displayName = translatedName.isEmpty ? 'غير معروف' : translatedName;

    final logoWidget = SizedBox(
      width: 29,
      height: 29,
      child: logo.isEmpty
          ? Icon(Icons.shield_outlined, size: 25, color: mutedTextColor)
          : Image.network(
              logo,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  Icon(Icons.shield_outlined, size: 25, color: mutedTextColor),
            ),
    );

    final nameWidget = Flexible(
      child: Text(
        displayName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: isHome ? TextAlign.right : TextAlign.left,
        style: TextStyle(
          color: mainTextColor,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
    );

    return Row(
      mainAxisAlignment:
          isHome ? MainAxisAlignment.start : MainAxisAlignment.end,
      children: isHome
          ? [logoWidget, const SizedBox(width: 5), nameWidget]
          : [nameWidget, const SizedBox(width: 5), logoWidget],
    );
  }

  Widget _buildMatchCenter(Map<dynamic, dynamic> match) {
    final status = _effectiveStatus(match);
    final homeScore = match['scoreHome']?.toString() ?? '-';
    final awayScore = match['scoreAway']?.toString() ?? '-';
    final hasScores = match['scoreHome'] != null && match['scoreAway'] != null;

    if (status == 'HT') {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildScore(homeScore, awayScore),
          const SizedBox(height: 5),
          _buildBadge('استراحة', breakColor, breakColor),
        ],
      );
    }

    if (status == 'LIVE') {
      final minute = (match['minute'] ?? '').toString().trim();
      final displayMin = minute.isNotEmpty
          ? minute
          : ApiService.computeLiveMinute(match);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildScore(homeScore, awayScore),
          const SizedBox(height: 4),
          _buildLiveCircle(displayMin),
        ],
      );
    }

    if (status == 'FT') {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('انتهى', style: TextStyle(color: mutedTextColor, fontSize: 10)),
          const SizedBox(height: 3),
          _buildScore(homeScore, awayScore),
        ],
      );
    }

    if (hasScores) {
      final localDate = ApiService.getLocalMatchDate(
        match,
        _formatDate(selectedDate),
      );
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      try {
        final parts = localDate.split('-');
        final d = DateTime(
          int.parse(parts[0]),
          int.parse(parts[1]),
          int.parse(parts[2]),
        );
        if (d.isBefore(today) || status != 'NS') {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'انتهى',
                style: TextStyle(color: mutedTextColor, fontSize: 10),
              ),
              const SizedBox(height: 3),
              _buildScore(homeScore, awayScore),
            ],
          );
        }
      } catch (_) {}
    }

    if (status == 'PST' || status == 'CANC' || status == 'SUSP') {
      final label = status == 'PST'
          ? 'مؤجلة'
          : status == 'CANC'
              ? 'ألغيت'
              : 'متوقفة';
      return Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: liveColor,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          ApiService.getLocalMatchTime(match),
          style: TextStyle(
            color: mainTextColor,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'لم تبدأ',
          style: TextStyle(color: mutedTextColor, fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildLiveCircle(String minute) {
    final label = minute.isEmpty ? 'LIVE' : minute;
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final t = _pulseController.value;
        final scale = 1.0 + (t * 0.08);
        final opacity = 0.35 + (t * 0.45);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: liveColor.withValues(alpha: opacity * 0.55),
                        width: 1.6,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: liveColor.withValues(alpha: 0.08),
                    border: Border.all(color: liveColor, width: 1.5),
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: liveColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Opacity(
              opacity: 0.5 + (t * 0.5),
              child: Container(
                width: 5,
                height: 5,
                decoration: const BoxDecoration(
                  color: liveColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildScore(String home, String away) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          home,
          style: TextStyle(
            color: mainTextColor,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text('-', style: TextStyle(color: mutedTextColor, fontSize: 15)),
        ),
        Text(
          away,
          style: TextStyle(
            color: mainTextColor,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(String text, Color borderColor, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: borderColor, width: 1.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: textColor,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// صفحة تفاصيل مبسطة تعتمد على Map من ApiService (بدون API-Football)
/// استبدلها لاحقاً بـ MatchDetailsPage الكامل إن وُجد.
class _SimpleMatchDetailsPage extends StatefulWidget {
  final Map<dynamic, dynamic> match;

  const _SimpleMatchDetailsPage({required this.match});

  @override
  State<_SimpleMatchDetailsPage> createState() =>
      _SimpleMatchDetailsPageState();
}

class _SimpleMatchDetailsPageState extends State<_SimpleMatchDetailsPage> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    await ApiService.fetchSingleMatchDetails(widget.match);
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final home = (m['home'] ?? '').toString();
    final away = (m['away'] ?? '').toString();
    final status = (m['status'] ?? 'NS').toString().toUpperCase();
    final showScore = status == 'LIVE' ||
        status == 'FT' ||
        status == 'HT' ||
        m['scoreHome'] != null;

    final center = showScore
        ? '${m['scoreHome'] ?? 0}  -  ${m['scoreAway'] ?? 0}'
        : ApiService.getLocalMatchTime(m);

    final details = m['details'];
    final events = (details is Map && details['events'] is List)
        ? details['events'] as List
        : const [];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            FootballTranslations.league((m['league'] ?? '').toString()),
            style: const TextStyle(fontSize: 16),
          ),
          actions: [
            IconButton(
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              onPressed: _loading ? null : _refresh,
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      if ((m['homeLogo'] ?? '').toString().isNotEmpty)
                        Image.network(
                          m['homeLogo'].toString(),
                          width: 48,
                          height: 48,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.shield, size: 40),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        FootballTranslations.team(home),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    Text(
                      center,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      status == 'FT'
                          ? 'انتهت'
                          : status == 'LIVE'
                              ? (m['minute']?.toString() ?? 'مباشر')
                              : 'لم تبدأ',
                      style: TextStyle(
                        color: status == 'LIVE' ? Colors.red : Colors.grey,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Column(
                    children: [
                      if ((m['awayLogo'] ?? '').toString().isNotEmpty)
                        Image.network(
                          m['awayLogo'].toString(),
                          width: 48,
                          height: 48,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.shield, size: 40),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        FootballTranslations.team(away),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'الأحداث',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (events.isEmpty)
              const Text('لا توجد أحداث بعد.')
            else
              ...events.map((e) {
                if (e is! Map) return const SizedBox.shrink();
                return ListTile(
                  dense: true,
                  title: Text('${e['time'] ?? ''}  ${e['player'] ?? ''}'),
                  subtitle: Text('${e['type'] ?? ''}'),
                );
              }),
            const SizedBox(height: 12),
            Text(
              'الملعب: ${m['stadium'] ?? details is Map ? (details['stadium'] ?? '—') : '—'}',
            ),
            Text(
              'المصدر: ${AppConfig.proxyBaseUrl}',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
