import 'package:flutter/material.dart';
import 'app_config.dart';

class MatchDetailsPage extends StatefulWidget {
  final dynamic match;
  final bool isDark;
  final bool isLive;
  final String liveMinute;
  final String localTime;
  final List leagueStandings;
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
  int _subTabIndex = 0;
  bool _selectedHomeLineup = true;
  bool _loadingDetails = true;

  static const Color _bg = Color(0xFF0A0E17);
  static const Color _card = Color(0xFF151B28);
  static const Color _cardAlt = Color(0xFF1C2436);
  static const Color _border = Color(0xFF2A3347);
  static const Color _accent = Color(0xFF3B82F6);
  static const Color _gold = Color(0xFFFBBF24);
  static const Color _muted = Color(0xFF94A3B8);

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), v));
    }
    return const <String, dynamic>{};
  }

  List<dynamic> _asList(dynamic value) {
    return value is List ? value : const <dynamic>[];
  }

  String _pickFirstNonEmpty(List<dynamic> candidates, {String fallback = ''}) {
    for (final c in candidates) {
      final str = (c ?? '').toString().trim();
      if (str.isNotEmpty && str.toLowerCase() != 'null') {
        return str;
      }
    }
    return fallback;
  }

  String _normalizeStatus(Map<String, dynamic> m) {
    final raw = (m['status'] ?? m['statusShort'] ?? m['state'] ?? '')
        .toString()
        .trim()
        .toUpperCase();
    if (const {
      'FT',
      'AET',
      'PEN',
      'FINISHED',
      'COMPLETE',
      'COMPLETED',
      'FINAL',
      'CLOSED',
    }.contains(raw)) {
      return 'FT';
    }
    if (const {
      'LIVE',
      'IN_PLAY',
      'PAUSED',
      'HT',
      '1H',
      '2H',
      'ET',
      'BT',
      'P',
    }.contains(raw)) {
      return 'LIVE';
    }
    if (raw.isEmpty && (m['scoreHome'] != null || m['scoreAway'] != null)) {
      return 'FT';
    }
    return raw.isEmpty ? 'NS' : raw;
  }

  List> _extractMapsByKeys(
    Map<String, dynamic> source,
    List<String> keys,
  ) {
    for (final key in keys) {
      final val = source[key];
      if (val is List && val.isNotEmpty) {
        return val
            .whereType()
            .map((e) => _normalizePlayerMap(_asMap(e)))
            .toList();
      }
    }
    return const >[];
  }

  Map<String, dynamic> _normalizePlayerMap(Map<String, dynamic> raw) {
    final nested = raw['player'];
    final p = nested is Map ? _asMap(nested) : raw;
    final id = _pickFirstNonEmpty([p['id'], raw['id']]);
    final name = _pickFirstNonEmpty([
      p['name'],
      p['playerName'],
      raw['name'],
      raw['playerName'],
    ]);
    final pos = _pickFirstNonEmpty([
      p['pos'],
      p['positionName'],
      p['position'],
      raw['pos'],
    ]);
    final number = _pickFirstNonEmpty([
      p['number'],
      p['jerseyNum'],
      p['shirtNumber'],
      p['jersey'],
      raw['number'],
    ]);
    final photo = _pickFirstNonEmpty([
      p['photo'],
      p['imgUrl'],
      p['image'],
      p['avatar'],
      raw['photo'],
    ]);
    final rating = _pickFirstNonEmpty([
      p['rating'],
      raw['rating'],
    ]);

    return <String, dynamic>{
      ...raw,
      ...p,
      'id': id,
      'name': name.isNotEmpty
          ? name
          : (id.isNotEmpty
              ? (pos.isNotEmpty ? '#$id • $pos' : 'لاعب #$id')
              : 'لاعب'),
      'number': number,
      'pos': pos,
      'photo': photo,
      'rating': rating,
      'hasGoal': raw['hasGoal'] == true || p['hasGoal'] == true,
    };
  }

  Map<String, dynamic> _extractLineupsSource(
    Map<String, dynamic> d,
    Map<String, dynamic> m,
  ) {
    const keys = [
      'lineups',
      'predictedLineups',
      'predicted_lineups',
      'predicted',
      'lineup',
    ];
    for (final key in keys) {
      final val = d[key];
      if (val is Map && val.isNotEmpty) return _asMap(val);
    }
    for (final key in keys) {
      final val = m[key];
      if (val is Map && val.isNotEmpty) return _asMap(val);
    }
    return const <String, dynamic>{};
  }

  bool _isPredictedLineup(
    Map<String, dynamic> d,
    Map<String, dynamic> m,
    Map<String, dynamic> lineups,
  ) {
    if (lineups['isPredicted'] == true || lineups['predicted'] == true) {
      return true;
    }
    final home = _asMap(lineups['home']);
    final away = _asMap(lineups['away']);
    if (home['isPredicted'] == true || away['isPredicted'] == true) {
      return true;
    }
    if (d['predictedLineups'] is Map || d['predicted_lineups'] is Map) {
      return d['lineups'] == null ||
          (d['lineups'] is Map && (d['lineups'] as Map).isEmpty);
    }
    return m['predictedLineups'] is Map || m['predicted_lineups'] is Map;
  }

  Map<String, dynamic> _extractTeamLineup(
    Map<String, dynamic> lineups,
    bool isHome,
  ) {
    final primaryKeys = isHome
        ? ['home', 'homeTeam', 'homeLineup', 'team1']
        : ['away', 'awayTeam', 'awayLineup', 'team2'];
    for (final key in primaryKeys) {
      final candidate = lineups[key];
      if (candidate is Map && candidate.isNotEmpty) {
        return _asMap(candidate);
      }
    }
    return const <String, dynamic>{};
  }

  String _extractCoachName(
    Map<String, dynamic> teamData,
    Map<String, dynamic> lineups,
  ) {
    final coach = teamData['coach'] ?? lineups['coach'];
    if (coach is Map) {
      return _pickFirstNonEmpty([coach['name'], coach['title']]);
    }
    return _pickFirstNonEmpty([
      teamData['coachName'],
      teamData['coach'],
      teamData['manager'],
      lineups['coachName'],
    ]);
  }

  String _extractCoachPhoto(
    Map<String, dynamic> teamData,
    Map<String, dynamic> lineups,
  ) {
    final coach = teamData['coach'] ?? lineups['coach'];
    if (coach is Map) {
      return _pickFirstNonEmpty(
          [coach['photo'], coach['image'], coach['avatar']]);
    }
    return _pickFirstNonEmpty(
        [teamData['coachPhoto'], lineups['coachPhoto']]);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await widget.onLoadDetails();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _loadingDetails = false);
  }

  @override
  Widget build(BuildContext context) {
    final m = _asMap(widget.match);
    final d = _asMap(m['details']);
    final events = _asList(d['events']);
    final goalsList = events
        .where((e) => e is Map && e['type']?.toString() == 'goal')
        .toList();
    final status = _normalizeStatus(m);
    final isLive = widget.isLive || status == 'LIVE';
    final hasScore = m['scoreHome'] != null && m['scoreAway'] != null;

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
        backgroundColor: widget.isDark ? _bg : AppConfig.pageBg,
        body: SafeArea(
          child: Column(
            children: [
              Container(
                color: widget.isDark ? const Color(0xFF0F131C) : Colors.white,
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: Icon(Icons.arrow_back_ios_new,
                              size: 20,
                              color: widget.isDark
                                  ? Colors.white
                                  : Colors.black87),
                          onPressed: () => Navigator.pop(context, true),
                        ),
                        Expanded(
                          child: Text(
                            _pickFirstNonEmpty([m['league'], d['league']]),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: widget.isDark
                                  ? Colors.white70
                                  : Colors.black54,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.refresh,
                              size: 20,
                              color: widget.isDark
                                  ? Colors.white70
                                  : Colors.black54),
                          onPressed: () {
                            setState(() => _loadingDetails = true);
                            _load();
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                _bigLogo(_pickFirstNonEmpty(
                                    [m['homeLogo'], d['homeLogo']])),
                                const SizedBox(height: 8),
                                Text(
                                  _pickFirstNonEmpty([m['home']]),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: widget.isDark
                                        ? Colors.white
                                        : Colors.black87,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            children: [
                              Text(
                                (!isLive && status == 'NS' && !hasScore)
                                    ? widget.localTime
                                    : '${m['scoreHome'] ?? 0} - ${m['scoreAway'] ?? 0}',
                                style: TextStyle(
                                  color: widget.isDark
                                      ? Colors.white
                                      : Colors.black87,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 28,
                                  letterSpacing: 1.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isLive
                                      ? _gold
                                      : (widget.isDark
                                          ? Colors.white12
                                          : Colors.grey.shade200),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  isLive
                                      ? (widget.liveMinute.isNotEmpty
                                          ? widget.liveMinute
                                          : 'LIVE')
                                      : (status == 'FT' ? 'انتهت' : 'لم تبدأ'),
                                  style: TextStyle(
                                    color: isLive
                                        ? Colors.black
                                        : (widget.isDark
                                            ? Colors.white70
                                            : Colors.black54),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                _bigLogo(_pickFirstNonEmpty(
                                    [m['awayLogo'], d['awayLogo']])),
                                const SizedBox(height: 8),
                                Text(
                                  _pickFirstNonEmpty([m['away']]),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: widget.isDark
                                        ? Colors.white
                                        : Colors.black87,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (goalsList.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Divider(
                          color: widget.isDark
                              ? Colors.white12
                              : Colors.grey.shade300,
                          height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 10, horizontal: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: goalsList
                                    .where((g) =>
                                        g is Map && g['isHome'] == true)
                                    .map((g) {
                                  final gm = _asMap(g);
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 3),
                                    child: Text(
                                      "${gm['player'] ?? ''}  ${gm['time'] ?? ''}'",
                                      style: TextStyle(
                                        color: widget.isDark
                                            ? Colors.white70
                                            : Colors.black54,
                                        fontSize: 12,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: Icon(Icons.sports_soccer,
                                  size: 16, color: _gold),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: goalsList
                                    .where((g) =>
                                        g is Map && g['isHome'] != true)
                                    .map((g) {
                                  final gm = _asMap(g);
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 3),
                                    child: Text(
                                      "${gm['time'] ?? ''}'  ${gm['player'] ?? ''}",
                                      style: TextStyle(
                                        color: widget.isDark
                                            ? Colors.white70
                                            : Colors.black54,
                                        fontSize: 12,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else
                      const SizedBox(height: 14),
                    SizedBox(
                      height: 44,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        itemCount: tabs.length,
                        itemBuilder: (ctx, i) {
                          final active = _subTabIndex == i;
                          return GestureDetector(
                            onTap: () => setState(() => _subTabIndex = i),
                            child: Container(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: active
                                        ? _accent
                                        : Colors.transparent,
                                    width: 2.5,
                                  ),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                tabs[i],
                                style: TextStyle(
                                  color: active
                                      ? (widget.isDark
                                          ? Colors.white
                                          : _accent)
                                      : _muted,
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w500,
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
                        child: CircularProgressIndicator(color: _accent))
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
      return Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.08),
        ),
        child: const Icon(Icons.shield, color: _muted, size: 28),
      );
    }
    return Image.network(
      url,
      width: 52,
      height: 52,
      fit: BoxFit.contain,
      headers: AppConfig.imageHeaders,
      errorBuilder: (_, __, ___) => Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.08),
        ),
        child: const Icon(Icons.shield, color: _muted, size: 28),
      ),
    );
  }

  Widget _playerAvatar(String? url,
      {double radius = 20, double iconSize = 22}) {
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
                headers: AppConfig.imageHeaders,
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

  Widget _buildSubTabBody(Map<String, dynamic> d) {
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

  Widget _buildEventsView(Map<String, dynamic> d) {
    final events =
        _asList(d['events']).whereType().map(_asMap).toList();
    if (events.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد أحداث مسجلة لهذه المباراة حتى الآن.',
          style: TextStyle(color: _muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isDark ? _card : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: widget.isDark ? _border : AppConfig.borderColor),
          ),
          child: Row(
            children: [
              Expanded(
                child: isHome
                    ? Text(
                        "${e['player'] ?? ''}  ${e['time'] ?? ''}'",
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: widget.isDark ? Colors.white : Colors.black87,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(icon, style: const TextStyle(fontSize: 18)),
              ),
              Expanded(
                child: !isHome
                    ? Text(
                        "${e['time'] ?? ''}'  ${e['player'] ?? ''}",
                        textAlign: TextAlign.left,
                        style: TextStyle(
                          color: widget.isDark ? Colors.white : Colors.black87,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMatchInfoView(Map<String, dynamic> d) {
    final m = _asMap(widget.match);
    final info = _asMap(d['info']).isNotEmpty ? _asMap(d['info']) : d;
    final status = _normalizeStatus(m);

    final rows = <MapEntry<String, String>>[
      MapEntry(
        'البطولة',
        _pickFirstNonEmpty([m['league'], d['league']], fallback: 'غير متوفر'),
      ),
      MapEntry(
        'الجولة',
        _pickFirstNonEmpty([d['round'], info['round'], m['round']],
            fallback: 'غير متوفر'),
      ),
      MapEntry(
        'الموعد',
        widget.localTime.isNotEmpty
            ? widget.localTime
            : _pickFirstNonEmpty([m['time'], d['time']], fallback: 'غير متوفر'),
      ),
      MapEntry(
        'الحالة',
        widget.isLive || status == 'LIVE'
            ? (widget.liveMinute.isNotEmpty ? widget.liveMinute : 'مباشر')
            : (status == 'FT' ? 'انتهت' : 'لم تبدأ'),
      ),
      MapEntry(
        'الملعب',
        _pickFirstNonEmpty(
          [info['venue'], info['stadium'], m['stadium'], m['venue'], d['stadium'], d['venue']],
          fallback: 'غير متوفر',
        ),
      ),
      MapEntry(
        'الحكم',
        _pickFirstNonEmpty(
          [info['referee'], m['referee'], d['referee']],
          fallback: 'غير متوفر',
        ),
      ),
    ];

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final item = rows[i];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: widget.isDark ? _card : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: widget.isDark ? _border : AppConfig.borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                item.key,
                style: const TextStyle(color: _muted, fontSize: 13.5),
              ),
              Flexible(
                child: Text(
                  item.value,
                  textAlign: TextAlign.left,
                  style: TextStyle(
                    color: widget.isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlayerTile(Map<String, dynamic> p) {
    final hasGoal = p['hasGoal'] == true;
    final rating = (p['rating'] ?? '').toString().trim();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: widget.isDark ? _card : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: widget.isDark ? _border : AppConfig.borderColor),
      ),
      child: Row(
        children: [
          _playerAvatar(p['photo']?.toString()),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        p['name']?.toString() ?? 'لاعب',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.isDark ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (hasGoal) ...[
                      const SizedBox(width: 6),
                      const Text('⚽', style: TextStyle(fontSize: 13)),
                    ],
                  ],
                ),
                if ((p['pos']?.toString() ?? '').isNotEmpty)
                  Text(
                    p['pos']?.toString() ?? '',
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (rating.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: _gold.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                rating,
                style: const TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
              ),
            ),
          if ((p['number']?.toString() ?? '').isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                p['number']?.toString() ?? '',
                style: const TextStyle(
                  color: _accent,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTacticalLineupView(Map<String, dynamic> d) {
    final m = _asMap(widget.match);
    final lineups = _extractLineupsSource(d, m);
    final isPredicted = _isPredictedLineup(d, m, lineups);
    final teamData = _extractTeamLineup(lineups, _selectedHomeLineup);
    final formation = _pickFirstNonEmpty([teamData['formation'], lineups['formation']]);
    final starters = _extractMapsByKeys(
      teamData,
      const ['starters', 'startXI', 'startingXI', 'lineup', 'players'],
    );
    final bench = _extractMapsByKeys(
      teamData,
      const ['bench', 'substitutes', 'subs'],
    );
    final coachName = _extractCoachName(teamData, lineups);
    final coachPhoto = _extractCoachPhoto(teamData, lineups);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedHomeLineup = true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      color: _selectedHomeLineup ? _accent : _card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _selectedHomeLineup ? _accent : _border,
                      ),
                    ),
                    child: Text(
                      _pickFirstNonEmpty([m['home']], fallback: 'المضيف'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _selectedHomeLineup ? Colors.white : _muted,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedHomeLineup = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      color: !_selectedHomeLineup ? _accent : _card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: !_selectedHomeLineup ? _accent : _border,
                      ),
                    ),
                    child: Text(
                      _pickFirstNonEmpty([m['away']], fallback: 'الضيف'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: !_selectedHomeLineup ? Colors.white : _muted,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (isPredicted || formation.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (formation.isNotEmpty)
                  Text(
                    'الخطة: $formation',
                    style: const TextStyle(
                      color: _accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else
                  const SizedBox.shrink(),
                if (isPredicted)
                  const Text(
                    'تشكيلة متوقعة',
                    style: TextStyle(
                      color: _gold,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        if (coachName.isNotEmpty)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: widget.isDark ? _card : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: widget.isDark ? _border : AppConfig.borderColor),
            ),
            child: Row(
              children: [
                _playerAvatar(coachPhoto, radius: 18, iconSize: 18),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      coachName,
                      style: TextStyle(
                        color: widget.isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const Text(
                      'المدرب',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Expanded(
          child: (starters.isEmpty && bench.isEmpty)
              ? const Center(
                  child: Text(
                    'لا توجد تشكيلة متاحة.',
                    style: TextStyle(color: _muted),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                  children: [
                    if (starters.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          'التشكيلة الأساسية',
                          style: TextStyle(
                            color: _gold,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      ...starters.map((p) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _buildPlayerTile(p),
                          )),
                    ],
                    if (bench.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(0, 10, 0, 8),
                        child: Text(
                          'البدلاء',
                          style: TextStyle(
                            color: _muted,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      ...bench.map((p) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _buildPlayerTile(p),
                          )),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildStatsView(Map<String, dynamic> d) {
    final rawStats = _asList(d['stats']);
    final stats = rawStats.whereType().map(_asMap).toList();
    if (stats.isEmpty) {
      return const Center(
        child: Text(
          'الإحصائيات غير متوفرة حالياً.',
          style: TextStyle(color: _muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: stats.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final s = stats[i];
        final title = _pickFirstNonEmpty([s['title'], s['name']], fallback: 'إحصائية');
        final homeVal = _pickFirstNonEmpty([s['home'], s['homeValue']], fallback: '0');
        final awayVal = _pickFirstNonEmpty([s['away'], s['awayValue']], fallback: '0');
        final hNum = double.tryParse(homeVal.replaceAll('%', '')) ?? 0;
        final aNum = double.tryParse(awayVal.replaceAll('%', '')) ?? 0;
        final total = (hNum + aNum) <= 0 ? 1.0 : (hNum + aNum);
        final hRatio = (hNum / total).clamp(0.0, 1.0);

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: widget.isDark ? _card : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: widget.isDark ? _border : AppConfig.borderColor),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(homeVal,
                      style: TextStyle(
                          color: widget.isDark ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.w700)),
                  Text(title,
                      style: const TextStyle(color: _muted, fontSize: 12.5)),
                  Text(awayVal,
                      style: TextStyle(
                          color: widget.isDark ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Row(
                  children: [
                    Expanded(
                      flex: (hRatio * 1000).round().clamp(1, 999),
                      child: Container(height: 6, color: _accent),
                    ),
                    Expanded(
                      flex: ((1 - hRatio) * 1000).round().clamp(1, 999),
                      child: Container(
                        height: 6,
                        color: widget.isDark ? _cardAlt : Colors.grey.shade300,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildH2HView(Map<String, dynamic> d) {
    final rawH2h = _asList(d['h2h']);
    final items = rawH2h.whereType().map(_asMap).toList();
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'المواجهات المباشرة غير متوفرة حالياً.',
          style: TextStyle(color: _muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final item = items[i];
        final home = _pickFirstNonEmpty([item['home']], fallback: 'المضيف');
        final away = _pickFirstNonEmpty([item['away']], fallback: 'الضيف');
        final sh = _pickFirstNonEmpty([item['scoreHome']], fallback: '0');
        final sa = _pickFirstNonEmpty([item['scoreAway']], fallback: '0');
        final date = _pickFirstNonEmpty([item['date']]);

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isDark ? _card : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: widget.isDark ? _border : AppConfig.borderColor),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(home,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: widget.isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w600,
                        fontSize: 13)),
              ),
              Column(
                children: [
                  Text('$sh - $sa',
                      style: const TextStyle(
                          color: _gold,
                          fontWeight: FontWeight.w800,
                          fontSize: 14)),
                  if (date.isNotEmpty)
                    Text(date,
                        style: const TextStyle(color: _muted, fontSize: 11)),
                ],
              ),
              Expanded(
                child: Text(away,
                    textAlign: TextAlign.left,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: widget.isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w600,
                        fontSize: 13)),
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
        child: Text(
          'جدول الترتيب غير متوفر حالياً.',
          style: TextStyle(color: _muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: widget.leagueStandings.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final row = _asMap(widget.leagueStandings[i]);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isDark ? _card : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: widget.isDark ? _border : AppConfig.borderColor),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '${i + 1}',
                  style: TextStyle(
                    color: i < 4 ? _accent : _muted,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  row['team']?.toString() ?? row['name']?.toString() ?? '',
                  style: TextStyle(
                    color: widget.isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                row['pts']?.toString() ?? row['points']?.toString() ?? '0',
                style: const TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
