import 'dart:async';
import 'package:flutter/material.dart';

import 'date_selector.dart';
import 'match_service.dart';
import 'match_model.dart';
import 'api_config.dart';
import 'match_details_screen.dart';
import 'football_translations.dart';

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen>
    with TickerProviderStateMixin {
  final MatchService _matchService = MatchService();

  DateTime selectedDate = DateTime.now();

  List<FootballMatch> matches = [];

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

  bool get isDark => Theme.of(context).brightness == Brightness.dark;

  Color get backgroundColor =>
      isDark ? const Color(0xFF0F1115) : pageBackground;

  Color get cardColor => isDark ? const Color(0xFF161B22) : cardBackground;

  Color get mainTextColor => isDark ? const Color(0xFFE6EDF3) : textColor;

  Color get mutedTextColor => isDark ? const Color(0xFF8B949E) : secondaryText;

  Color get lineColor => isDark ? const Color(0xFF30363D) : dividerColor;

  /// ترتيب البطولات من الأقوى للأضعف (أرقام API-Football الشائعة)
  static const Map<int, int> leaguePriority = {
    // أوروبية كبرى
    2: 1, // Champions League
    3: 2, // Europa League
    848: 3, // Conference League
    // الدوريات الخمس الكبرى
    39: 10, // Premier League
    140: 11, // La Liga
    135: 12, // Serie A
    78: 13, // Bundesliga
    61: 14, // Ligue 1
    // أخرى قوية
    88: 20, // Eredivisie
    94: 21, // Primeira Liga
    203: 22, // Super Lig
    144: 23, // Belgian Pro League
    179: 24, // Scottish Premiership
    253: 25, // MLS
    71: 26, // Brasileirão
    128: 27, // Liga Profesional Argentina
    // عربية / محلية مهمة
    200: 30, // Botola Pro (Morocco) — تحقق من الـ id عندك
    307: 31, // Saudi Pro League
    233: 32, // Egyptian Premier League
    286: 33, // Qatar Stars League
    301: 34, // UAE Pro League
    262: 35, // Liga MX
    // كؤوس مهمة
    45: 40, // FA Cup
    48: 41, // League Cup
    143: 42, // Copa del Rey
    137: 43, // Coppa Italia
    81: 44, // DFB Pokal
    66: 45, // Coupe de France
    1: 5, // World Cup
    4: 6, // Euro
    9: 7, // Copa America
    15: 8, // FIFA Club World Cup
  };

  int _leagueRank(FootballMatch m) {
    return leaguePriority[m.leagueId] ?? 500;
  }

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    _loadMatches();

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 60),
      (timer) {
        if (!mounted || isLoading) return;
        _loadMatches(showLoading: false);
      },
    );
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString();
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  List<FootballMatch> _sortMatches(List<FootballMatch> list) {
    final sorted = List<FootballMatch>.from(list);

    sorted.sort((a, b) {
      // 1) ترتيب البطولة
      final pr = _leagueRank(a).compareTo(_leagueRank(b));
      if (pr != 0) return pr;

      // 2) داخل نفس البطولة: المباشر أولاً ثم الاستراحة ثم الباقي
      final sa = _statusWeight(a);
      final sb = _statusWeight(b);
      if (sa != sb) return sa.compareTo(sb);

      // 3) حسب وقت المباراة
      return a.date.compareTo(b.date);
    });

    return sorted;
  }

  int _statusWeight(FootballMatch m) {
    final s = _effectiveStatus(m);
    if (s == 'LIVE') return 0;
    if (s == 'HT') return 1;
    if (s == 'NS' || s == 'TBD') return 2;
    if (s == 'FT') return 3;
    return 4;
  }

  Future<void> _loadMatches({
    bool showLoading = true,
  }) async {
    if (!mounted) return;

    final currentRequestId = ++_requestId;
    final requestedDate = selectedDate;

    if (showLoading) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      final endpoint = Uri.parse(
        ApiConfig.matchesEndpoint,
      ).replace(
        queryParameters: {
          't': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );

      final result = await _matchService.fetchMatches(
        endpoint: endpoint,
      );

      if (!mounted || currentRequestId != _requestId) return;

      final targetDateStr = _formatDate(requestedDate);
      final filteredByDate = result.where((m) {
        final matchDateStr = _formatDate(m.date.toLocal());
        return matchDateStr == targetDateStr;
      }).toList();

      setState(() {
        matches = _sortMatches(filteredByDate);
        isLoading = false;
        errorMessage = null;
      });
    } catch (error) {
      if (!mounted || currentRequestId != _requestId) return;

      if (!showLoading && matches.isNotEmpty) {
        debugPrint('RIFGOAL AUTO REFRESH ERROR: $error');
        return;
      }

      setState(() {
        isLoading = false;
        errorMessage = error.toString().replaceFirst(
              'Exception: ',
              '',
            );
      });
    }
  }

  Future<void> _openMatchDetails(FootballMatch match) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MatchDetailsScreen(
          match: match,
          onLoadEvents: () => _matchService.fetchMatchEvents(match.id),
          onLoadLineups: () => _matchService.fetchMatchLineups(match.id),
          onLoadStatistics: () => _matchService.fetchMatchStatistics(match.id),
          onLoadHeadToHead: () => _matchService.fetchHeadToHead(
            match.homeTeamId,
            match.awayTeamId,
          ),
        ),
      ),
    );
    // بعد الرجوع: أعد جلب القائمة حتى تظهر FT والنتيجة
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
    _matchService.dispose();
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

              setState(() {
                selectedDate = date;
              });

              _loadMatches();
            },
          ),
          Expanded(
            child: _buildMatchesContent(),
          ),
        ],
      ),
    );
  }

  Widget _buildMatchesContent() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: orange,
        ),
      );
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
            Icon(
              Icons.sports_soccer_outlined,
              size: 65,
              color: mutedTextColor,
            ),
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
                style: TextStyle(
                  color: mutedTextColor,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // تجميع حسب الدوري مع الحفاظ على ترتيب الأولوية
    final groupedMatches = <String, List<FootballMatch>>{};
    final groupOrder = <String>[];

    for (final match in matches) {
      final key = '${match.leagueId}_${match.leagueName}';
      if (!groupedMatches.containsKey(key)) {
        groupOrder.add(key);
        groupedMatches[key] = [];
      }
      groupedMatches[key]!.add(match);
    }

    // ترتيب المجموعات صراحة حسب أقوى بطولة
    groupOrder.sort((ka, kb) {
      final ma = groupedMatches[ka]!.first;
      final mb = groupedMatches[kb]!.first;
      final pr = _leagueRank(ma).compareTo(_leagueRank(mb));
      if (pr != 0) return pr;
      return ma.leagueName.compareTo(mb.leagueName);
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
          return _buildLeagueCard(
            key,
            groupedMatches[key]!,
          );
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
            Icon(
              icon,
              size: 55,
              color: orange,
            ),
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
              style: TextStyle(
                color: mutedTextColor,
                fontSize: 13,
              ),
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
    List<FootballMatch> leagueMatches,
  ) {
    if (leagueMatches.isEmpty) {
      return const SizedBox.shrink();
    }

    final leagueName = FootballTranslations.league(
      leagueMatches.first.leagueName,
    );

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
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 12,
                ),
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
                      style: TextStyle(
                        color: mutedTextColor,
                        fontSize: 11,
                      ),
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
            Divider(
              height: 1,
              color: lineColor,
            ),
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

  Widget _buildMatchRow(FootballMatch match) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openMatchDetails(match),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 11,
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildTeamCell(
                  name: match.homeTeam,
                  logo: match.homeLogo,
                  isHome: true,
                ),
              ),
              SizedBox(
                width: 92,
                child: _buildMatchCenter(match),
              ),
              Expanded(
                child: _buildTeamCell(
                  name: match.awayTeam,
                  logo: match.awayLogo,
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
          ? Icon(
              Icons.shield_outlined,
              size: 25,
              color: mutedTextColor,
            )
          : Image.network(
              logo,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                return Icon(
                  Icons.shield_outlined,
                  size: 25,
                  color: mutedTextColor,
                );
              },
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
          ? [
              logoWidget,
              const SizedBox(width: 5),
              nameWidget,
            ]
          : [
              nameWidget,
              const SizedBox(width: 5),
              logoWidget,
            ],
    );
  }

  String _effectiveStatus(FootballMatch match) {
    final raw = match.status.trim().toUpperCase();
    if (raw == 'HT') return 'HT';

    const finishedCodes = {
      'FT',
      'AET',
      'PEN',
      'FINISHED',
      'COMPLETE',
      'COMPLETED',
      'FINAL',
      'CLOSED',
      'AWARDED',
    };
    if (match.isFinished || finishedCodes.contains(raw)) {
      return 'FT';
    }

    const liveCodes = {
      'LIVE',
      'IN_PLAY',
      'PAUSED',
      '1H',
      '2H',
      'ET',
      'BT',
      'P',
    };
    if (match.isLive || liveCodes.contains(raw)) {
      return 'LIVE';
    }

    if (const {'PST', 'CANC', 'SUSP', 'TBD'}.contains(raw)) {
      return raw;
    }

    final now = DateTime.now();
    final localMatchDate = match.date.toLocal();
    final isPastDay =
        DateTime(localMatchDate.year, localMatchDate.month, localMatchDate.day)
            .isBefore(DateTime(now.year, now.month, now.day));
    final hasScores = match.homeScore != null && match.awayScore != null;

    // يوم سابق: أي مباراة غير مؤجلة/ملغاة ومعها نتيجة = انتهت
    if (isPastDay &&
        raw != 'PST' &&
        raw != 'CANC' &&
        raw != 'SUSP' &&
        raw != 'TBD') {
      if (hasScores) return 'FT';
      // حتى بدون نتيجة ظاهرة من المصدر، بعد مرور اليوم غالباً انتهت
      // لكن نفضل NS فقط إذا فعلاً ما في scores والوقت كان مستقبلي خطأً
      if (raw == 'NS' || raw.isEmpty) {
        // إن وقت المباراة مضى بأكثر من ساعتين نعتبرها انتهت للعرض
        if (localMatchDate.isBefore(now.subtract(const Duration(hours: 2)))) {
          return 'FT';
        }
      }
    }

    return raw.isEmpty ? 'NS' : raw;
  }

  Widget _buildMatchCenter(FootballMatch match) {
    final homeScore = match.homeScore?.toString() ?? '-';
    final awayScore = match.awayScore?.toString() ?? '-';
    final status = _effectiveStatus(match);
    final hasScores = match.homeScore != null && match.awayScore != null;

    // إذا وصلت نتيجة رقمية نعرضها (إلا إذا المباراة لم تبدأ فعلياً اليوم)
    if (hasScores && (status == 'FT' || status == 'LIVE' || status == 'HT')) {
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
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildScore(homeScore, awayScore),
            const SizedBox(height: 4),
            _buildLiveCircle(match.elapsed),
          ],
        );
      }
      // FT أو أي حالة منتهية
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

    // نتيجة موجودة لكن الحالة ما زالت NS (بيانات ناقصة) → اعرض النتيجة
    if (hasScores && status != 'NS' && status != 'TBD') {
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
      // hasScores + NS: يوم سابق غالباً
      final local = match.date.toLocal();
      final now = DateTime.now();
      final isPast = DateTime(local.year, local.month, local.day)
          .isBefore(DateTime(now.year, now.month, now.day));
      if (isPast || local.isBefore(now.subtract(const Duration(hours: 2)))) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('انتهى', style: TextStyle(color: mutedTextColor, fontSize: 10)),
            const SizedBox(height: 3),
            _buildScore(homeScore, awayScore),
          ],
        );
      }
    }

    if (status == 'PST' || status == 'CANC' || status == 'SUSP') {
      return Text(
        _statusText(match, normalizedStatus: status),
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
          _matchTime(match.date),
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

  /// دائرة الدقيقة المباشرة مع نبض مثل يلاشوت
  Widget _buildLiveCircle(int? elapsed) {
    final minute = elapsed != null ? "$elapsed'" : "LIVE";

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
                // حلقة نبض خارجية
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
                // الدائرة الأساسية
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: liveColor.withValues(alpha: 0.08),
                    border: Border.all(
                      color: liveColor,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    minute,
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
            // نقطة حمراء نابضة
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
          child: Text(
            '-',
            style: TextStyle(
              color: mutedTextColor,
              fontSize: 15,
            ),
          ),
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

  Widget _buildBadge(
    String text,
    Color borderColor,
    Color textColor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        border: Border.all(
          color: borderColor,
          width: 1.2,
        ),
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

  String _matchTime(DateTime date) {
    final localDate = date.toLocal();
    final hour = localDate.hour.toString().padLeft(2, '0');
    final minute = localDate.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  String _statusText(FootballMatch match, {String? normalizedStatus}) {
    final status = normalizedStatus ?? _effectiveStatus(match);
    if (status == 'HT') return 'استراحة';

    if (status == 'LIVE') {
      return match.elapsed != null ? "مباشر ${match.elapsed}'" : 'مباشر';
    }

    if (status == 'FT') return 'انتهت';

    switch (status) {
      case 'NS':
        return 'لم تبدأ';
      case 'PST':
        return 'مؤجلة';
      case 'CANC':
        return 'ألغيت';
      case 'SUSP':
        return 'متوقفة';
      case 'TBD':
        return 'لم يحدد الموعد';
      default:
        return match.statusLong.isEmpty ? 'موعد المباراة' : match.statusLong;
    }
  }
}
