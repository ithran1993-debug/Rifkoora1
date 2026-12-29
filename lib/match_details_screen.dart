import 'package:flutter/material.dart';
import 'match_model.dart';
import 'football_translations.dart';

class MatchEventItem {
  final String minute;
  final String type; // 'goal', 'card_yellow', 'card_red', 'sub'
  final String player;
  final String? detail;
  final bool isHome;

  const MatchEventItem({
    required this.minute,
    required this.type,
    required this.player,
    this.detail,
    required this.isHome,
  });
}

class MatchLineupData {
  final String formation;
  final List<String> startXI;
  final List<String> substitutes;
  /// true = تشكيلة رسمية مؤكدة، false = متوقعة
  final bool isConfirmed;

  const MatchLineupData({
    required this.formation,
    required this.startXI,
    required this.substitutes,
    this.isConfirmed = false,
  });
}

class MatchStatItem {
  final String label;
  final String homeValue;
  final String awayValue;
  final double homeRatio; // 0.0 to 1.0

  const MatchStatItem({
    required this.label,
    required this.homeValue,
    required this.awayValue,
    required this.homeRatio,
  });
}

class HeadToHeadItem {
  final String date;
  final String league;
  final String homeTeam;
  final String awayTeam;
  final String score;

  const HeadToHeadItem({
    required this.date,
    required this.league,
    required this.homeTeam,
    required this.awayTeam,
    required this.score,
  });
}

class StandingRowItem {
  final int rank;
  final String teamName;
  final int played;
  final int points;
  final bool isHighlighted;

  const StandingRowItem({
    required this.rank,
    required this.teamName,
    required this.played,
    required this.points,
    this.isHighlighted = false,
  });
}

class MatchDetailsScreen extends StatefulWidget {
  final FootballMatch match;
  final Future<List<MatchEventItem>> Function()? onLoadEvents;
  final Future<Map<String, MatchLineupData>> Function()? onLoadLineups;
  final Future<List<MatchStatItem>> Function()? onLoadStatistics;
  final Future<List<HeadToHeadItem>> Function()? onLoadHeadToHead;
  final Future<List<StandingRowItem>> Function()? onLoadStandings;

  const MatchDetailsScreen({
    super.key,
    required this.match,
    this.onLoadEvents,
    this.onLoadLineups,
    this.onLoadStatistics,
    this.onLoadHeadToHead,
    this.onLoadStandings,
  });

  @override
  State<MatchDetailsScreen> createState() => _MatchDetailsScreenState();
}

class _MatchDetailsScreenState extends State<MatchDetailsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _selectedLineupTeamIndex = 0; // 0 = home, 1 = away
  bool _isRefreshing = false;

  late Future<List<MatchEventItem>> _eventsFuture;
  late Future<Map<String, MatchLineupData>> _lineupsFuture;
  late Future<List<MatchStatItem>> _statsFuture;
  late Future<List<HeadToHeadItem>> _h2hFuture;
  late Future<List<StandingRowItem>> _standingsFuture;

  static const List<String> _tabs = [
    'الأحداث',
    'التفاصيل',
    'التشكيلة',
    'الإحصائيات',
    'المواجهات',
    'الترتيب',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _initFutures();
  }

  void _initFutures() {
    _eventsFuture =
        widget.onLoadEvents?.call() ?? Future.value(const <MatchEventItem>[]);
    _lineupsFuture = widget.onLoadLineups?.call() ??
        Future.value(const <String, MatchLineupData>{});
    _statsFuture = widget.onLoadStatistics?.call() ??
        Future.value(const <MatchStatItem>[]);
    _h2hFuture = widget.onLoadHeadToHead?.call() ??
        Future.value(const <HeadToHeadItem>[]);
    _standingsFuture = widget.onLoadStandings?.call() ??
        Future.value(const <StandingRowItem>[]);
  }

  Future<void> _refreshAll() async {
    if (_isRefreshing) return;
    setState(() {
      _isRefreshing = true;
      _initFutures();
    });
    await Future.wait([
      _eventsFuture.catchError((_) => const <MatchEventItem>[]),
      _lineupsFuture.catchError((_) => const <String, MatchLineupData>{}),
      _statsFuture.catchError((_) => const <MatchStatItem>[]),
      _h2hFuture.catchError((_) => const <HeadToHeadItem>[]),
      _standingsFuture.catchError((_) => const <StandingRowItem>[]),
    ]);
    if (mounted) {
      setState(() => _isRefreshing = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _formatKickoff(DateTime date) {
    final local = date.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final Color bgColor =
        isDark ? const Color(0xFF0D1117) : const Color(0xFFF5F7FA);
    final Color cardColor = isDark ? const Color(0xFF161B22) : Colors.white;
    final Color mutedColor = theme.colorScheme.onSurfaceVariant;

    // نعرض النتيجة فقط إذا المباراة مباشرة أو انتهت
    final bool showScore = match.isLive || match.isFinished;

    final String centerScoreOrTime = showScore
        ? '${match.homeScore ?? 0}  -  ${match.awayScore ?? 0}'
        : _formatKickoff(match.date);

    final String statusText = match.isLive
        ? (match.elapsed != null ? "${match.elapsed}'" : 'مباشر')
        : match.isFinished
            ? 'انتهت'
            : 'لم تبدأ';

    final Color statusBg = match.isLive
        ? const Color(0xFF3A1215)
        : theme.colorScheme.primary.withValues(alpha: 0.12);

    final Color statusFg =
        match.isLive ? const Color(0xFFFF5A5F) : theme.colorScheme.primary;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bgColor,
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              pinned: true,
              elevation: 0,
              backgroundColor: isDark ? const Color(0xFF0F141A) : Colors.white,
              foregroundColor: isDark ? Colors.white : Colors.black87,
              centerTitle: true,
              title: Text(
                FootballTranslations.league(match.leagueName),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              leading: IconButton(
                icon: _isRefreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                onPressed: _refreshAll,
                tooltip: 'تحديث',
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(176),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: _TeamHeader(
                              name: match.homeTeam,
                              logo: match.homeLogo,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  centerScoreOrTime,
                                  style: TextStyle(
                                    fontSize: showScore ? 28 : 26,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusBg,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (match.isLive) ...[
                                        const CircleAvatar(
                                          radius: 3.5,
                                          backgroundColor: Color(0xFFFF5A5F),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(
                                        statusText,
                                        style: TextStyle(
                                          color: statusFg,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: _TeamHeader(
                              name: match.awayTeam,
                              logo: match.awayLogo,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TabBar(
                      controller: _tabController,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      indicatorWeight: 3,
                      indicatorColor: const Color(0xFF0A84FF),
                      labelColor:
                          isDark ? Colors.white : const Color(0xFF0A84FF),
                      unselectedLabelColor: mutedColor,
                      tabs: _tabs.map((t) => Tab(text: t)).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],
          body: TabBarView(
            controller: _tabController,
            children: [
              _EventsTab(future: _eventsFuture, cardColor: cardColor),
              _DetailsTab(match: match, cardColor: cardColor),
              _LineupsTab(
                match: match,
                future: _lineupsFuture,
                cardColor: cardColor,
                selectedIndex: _selectedLineupTeamIndex,
                onSelectTeam: (i) =>
                    setState(() => _selectedLineupTeamIndex = i),
              ),
              _StatsTab(future: _statsFuture, cardColor: cardColor),
              _HeadToHeadTab(future: _h2hFuture, cardColor: cardColor),
              _StandingsTab(future: _standingsFuture, cardColor: cardColor),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeamHeader extends StatelessWidget {
  final String name;
  final String logo;

  const _TeamHeader({required this.name, required this.logo});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: 54,
          height: 54,
          child: logo.isEmpty
              ? const Icon(Icons.shield_outlined, size: 42)
              : Image.network(
                  logo,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.shield_outlined, size: 42),
                ),
        ),
        const SizedBox(height: 6),
        Text(
          FootballTranslations.team(name),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}

class _EventsTab extends StatelessWidget {
  final Future<List<MatchEventItem>> future;
  final Color cardColor;

  const _EventsTab({required this.future, required this.cardColor});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MatchEventItem>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snapshot.data ?? const [];
        if (items.isEmpty) {
          return const _EmptyState(
              text: 'لا توجد أحداث مسجلة لهذه المباراة حتى الآن.');
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final e = items[index];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Text(
                    "${e.minute}'",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    e.type == 'goal'
                        ? Icons.sports_soccer
                        : e.type == 'sub'
                            ? Icons.swap_horiz
                            : Icons.square,
                    size: 18,
                    color: e.type == 'card_red'
                        ? Colors.red
                        : e.type == 'card_yellow'
                            ? Colors.amber
                            : const Color(0xFF0A84FF),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.player,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        if (e.detail != null && e.detail!.isNotEmpty)
                          Text(e.detail!, style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                  Text(
                    e.isHome ? 'صاحب الأرض' : 'الضيف',
                    style: const TextStyle(fontSize: 11),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _DetailsTab extends StatelessWidget {
  final FootballMatch match;
  final Color cardColor;

  const _DetailsTab({required this.match, required this.cardColor});

  @override
  Widget build(BuildContext context) {
    final dt = match.date.toLocal();
    final dateStr =
        '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    final timeStr =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    final rows = [
      (
        'البطولة',
        FootballTranslations.league(match.leagueName),
        Icons.emoji_events_outlined
      ),
      ('التاريخ', dateStr, Icons.calendar_today_outlined),
      ('التوقيت', timeStr, Icons.schedule),
      ('الملعب', _orDefault(match.stadium), Icons.stadium_outlined),
      ('الحكم', _orDefault(match.referee), Icons.sports),
      ('البلد', _orDefault(match.leagueCountry), Icons.flag_outlined),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: List.generate(rows.length, (i) {
              final (label, value, icon) = rows[i];
              return Column(
                children: [
                  ListTile(
                    leading: Icon(icon, color: const Color(0xFF0A84FF)),
                    title: Text(label, style: const TextStyle(fontSize: 14)),
                    trailing: Text(
                      value,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  if (i < rows.length - 1) const Divider(height: 1),
                ],
              );
            }),
          ),
        ),
      ],
    );
  }

  static String _orDefault(String? v) =>
      (v == null || v.trim().isEmpty) ? 'غير متوفر' : v;
}

class _LineupsTab extends StatelessWidget {
  final FootballMatch match;
  final Future<Map<String, MatchLineupData>> future;
  final Color cardColor;
  final int selectedIndex;
  final ValueChanged<int> onSelectTeam;

  const _LineupsTab({
    required this.match,
    required this.future,
    required this.cardColor,
    required this.selectedIndex,
    required this.onSelectTeam,
  });

  @override
  Widget build(BuildContext context) {
    final homeName = FootballTranslations.team(match.homeTeam);
    final awayName = FootballTranslations.team(match.awayTeam);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            children: [
              Expanded(
                child: _TeamSegmentBtn(
                  label: homeName,
                  selected: selectedIndex == 0,
                  onTap: () => onSelectTeam(0),
                ),
              ),
              Expanded(
                child: _TeamSegmentBtn(
                  label: awayName,
                  selected: selectedIndex == 1,
                  onTap: () => onSelectTeam(1),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FutureBuilder<Map<String, MatchLineupData>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final data = snapshot.data ?? const <String, MatchLineupData>{};
            final key = selectedIndex == 0 ? 'home' : 'away';
            final lineup = data[key];

            final hasStartXI = lineup != null && lineup.startXI.isNotEmpty;
            final hasSubs = lineup != null && lineup.substitutes.isNotEmpty;
            final hasAnyData = hasStartXI ||
                hasSubs ||
                (lineup != null && lineup.formation.trim().isNotEmpty);

            if (!hasAnyData) {
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const _EmptyState(
                  text: 'لم تُعلن التشكيلة بعد (رسمية أو متوقعة).',
                ),
              );
            }

            final isConfirmed = lineup!.isConfirmed;
            final titleLabel =
                isConfirmed ? 'التشكيلة الأساسية' : 'التشكيلة المتوقعة';

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'الخطة: ${lineup.formation.isEmpty ? "غير محددة" : lineup.formation}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isConfirmed
                              ? const Color(0xFF0A84FF).withValues(alpha: 0.15)
                              : Colors.orange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isConfirmed ? 'رسمية' : 'متوقعة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isConfirmed
                                ? const Color(0xFF0A84FF)
                                : Colors.orange.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (hasStartXI) ...[
                    Text(
                      titleLabel,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    ...lineup.startXI.map((p) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Text('• $p'),
                        )),
                  ],
                  if (hasSubs) ...[
                    if (hasStartXI) const Divider(height: 24),
                    const Text(
                      'البدلاء',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ...lineup.substitutes.map((p) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text('- $p'),
                        )),
                  ],
                  if (!hasStartXI && !hasSubs)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'تم الإعلان عن الخطة فقط، الأسماء لم تصل بعد.',
                        style: TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _TeamSegmentBtn extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TeamSegmentBtn({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0A84FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? Colors.white : null,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class _StatsTab extends StatelessWidget {
  final Future<List<MatchStatItem>> future;
  final Color cardColor;

  const _StatsTab({required this.future, required this.cardColor});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MatchStatItem>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final stats = snapshot.data ?? const [];
        if (stats.isEmpty) {
          return const _EmptyState(
              text: 'لا تتوفر إحصائيات لهذه المباراة حالياً.');
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: stats.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final s = stats[i];
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(s.homeValue,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(s.label, style: const TextStyle(fontSize: 13)),
                      Text(s.awayValue,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: s.homeRatio.clamp(0.0, 1.0),
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _HeadToHeadTab extends StatelessWidget {
  final Future<List<HeadToHeadItem>> future;
  final Color cardColor;

  const _HeadToHeadTab({required this.future, required this.cardColor});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<HeadToHeadItem>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snapshot.data ?? const [];
        if (items.isEmpty) {
          return const _EmptyState(
              text: 'لا تتوفر سجلات مواجهات سابقة حالياً.');
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final h = items[i];
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Text(h.date, style: const TextStyle(fontSize: 12)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${FootballTranslations.team(h.homeTeam)}  ${h.score}  ${FootballTranslations.team(h.awayTeam)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _StandingsTab extends StatelessWidget {
  final Future<List<StandingRowItem>> future;
  final Color cardColor;

  const _StandingsTab({required this.future, required this.cardColor});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<StandingRowItem>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data ?? const [];
        if (rows.isEmpty) {
          return const _EmptyState(text: 'لا يتوفر جدول الترتيب حالياً.');
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final r = rows[i];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: r.isHighlighted
                    ? const Color(0xFF0A84FF).withValues(alpha: 0.12)
                    : cardColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text('${r.rank}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  Expanded(
                    child: Text(
                      FootballTranslations.team(r.teamName),
                      style: TextStyle(
                        fontWeight:
                            r.isHighlighted ? FontWeight.bold : FontWeight.w500,
                        color: r.isHighlighted ? const Color(0xFF0A84FF) : null,
                      ),
                    ),
                  ),
                  Text('لعب ${r.played}  •  ${r.points} نقطة'),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String text;
  const _EmptyState({required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}
