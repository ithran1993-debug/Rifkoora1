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
            widget.isDark ? const Color(0xFF0B1120) : AppConfig.pageBg,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 600;
              return Column(
                children: [
                  Container(
                    color: const Color(0xFF121518),
                    padding: EdgeInsets.only(
                      top: 8,
                      left: isWide ? 24 : 12,
                      right: isWide ? 24 : 12,
                    ),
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
                                _pickFirstNonEmpty([m['league'], d['league']]),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.refresh,
                                  color: Colors.white70, size: 20),
                              onPressed: () {
                                setState(() => _loadingDetails = true);
                                _load();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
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
                                            color: Colors.redAccent
                                                .withValues(alpha: 0.5))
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
                                            : (status == 'FT'
                                                ? 'انتهت'
                                                : 'لم تبدأ'),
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
                                  _bigLogo(_pickFirstNonEmpty(
                                      [m['awayLogo'], d['awayLogo']])),
                                  const SizedBox(height: 8),
                                  Text(
                                    _pickFirstNonEmpty([m['away']]),
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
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
                                        .where((g) =>
                                            g is Map && g['isHome'] == true)
                                        .map((g) {
                                      final gm = _asMap(g);
                                      return Text(
                                        "${gm['player'] ?? ''} ${gm['time'] ?? ''}",
                                        style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11.5),
                                      );
                                    }).toList(),
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 10),
                                  child: Icon(Icons.sports_soccer,
                                      size: 14, color: Colors.white54),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: goalsList
                                        .where((g) =>
                                            g is Map && g['isHome'] != true)
                                        .map((g) {
                                      final gm = _asMap(g);
                                      return Text(
                                        "${gm['player'] ?? ''} ${gm['time'] ?? ''}",
                                        style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11.5),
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
                          height: 42,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: tabs.length,
                            itemBuilder: (ctx, i) {
                              final active = _subTabIndex == i;
                              return GestureDetector(
                                onTap: () => setState(() => _subTabIndex = i),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14),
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
                                      color: active
                                          ? Colors.white
                                          : Colors.white54,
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
                            child: CircularProgressIndicator(
                                color: AppConfig.primaryBlue))
                        : _buildSubTabBody(d, isWide),
                  ),
                ],
              );
            },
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
      headers: AppConfig.imageHeaders,
      errorBuilder: (_, __, ___) => const CircleAvatar(
        radius: 26,
        backgroundColor: Colors.white12,
        child: Icon(Icons.shield, color: Colors.white54, size: 28),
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

  Widget _buildSubTabBody(Map<String, dynamic> d, bool isWide) {
    switch (_subTabIndex) {
      case 0:
        return _buildEventsView(d, isWide);
      case 1:
        return _buildMatchInfoView(d, isWide);
      case 2:
        return _buildTacticalLineupView(d, isWide);
      case 3:
        return _buildStatsView(d, isWide);
      case 4:
        return _buildH2HView(d, isWide);
      case 5:
        return _buildMiniStandingsView(isWide);
      default:
        return _buildEventsView(d, isWide);
    }
  }

  Widget _buildEventsView(Map<String, dynamic> d, bool isWide) {
    final events = _asList(d['events']).whereType().map(_asMap).toList();
    if (events.isEmpty) {
      return const Center(
        child: Text('لا توجد أحداث مسجلة لهذه المباراة حتى الآن.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 24 : 14, vertical: 14),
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
            border: Border.all(color: AppConfig.borderColor),
          ),
          child: Row(
            children: [
              Expanded(
                child: isHome
                    ? Text(
                        '${e['player'] ?? ''} (${e['time'] ?? ''})',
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
                        '(${e['time'] ?? ''}) ${e['player'] ?? ''}',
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

  Widget _buildMatchInfoView(Map<String, dynamic> d, bool isWide) {
    final m = _asMap(widget.match);
    final leagueVal =
        _pickFirstNonEmpty([m['league'], d['league']], fallback: '-');
    final roundVal = _pickFirstNonEmpty([d['round'], m['round']]);
    final dateVal = _pickFirstNonEmpty([m['date'], d['date']], fallback: '-');
    final timeVal = _pickFirstNonEmpty(
        [widget.localTime, m['time'], d['time']],
        fallback: '-');
    final stadiumVal = _pickFirstNonEmpty(
        [d['stadium'], m['stadium'], d['venue'], m['venue']]);
    final channelVal = _pickFirstNonEmpty([m['channel'], d['channel']]);
    final commentatorVal =
        _pickFirstNonEmpty([m['commentator'], d['commentator']]);
    final refereeVal = _pickFirstNonEmpty([d['referee'], m['referee']]);

    final items = [
      {'label': '🏆 البطولة', 'value': leagueVal},
      if (roundVal.isNotEmpty) {'label': '📌 الجولة', 'value': roundVal},
      {'label': '📅 التاريخ', 'value': dateVal},
      {'label': '⏰ التوقيت', 'value': timeVal},
      if (stadiumVal.isNotEmpty) {'label': '🏟️ الملعب', 'value': stadiumVal},
      if (channelVal.isNotEmpty)
        {'label': '📺 القناة الناقلة', 'value': channelVal},
      if (commentatorVal.isNotEmpty)
        {'label': '🎙️ المعلق', 'value': commentatorVal},
      if (refereeVal.isNotEmpty)
        {'label': '🏁 حكم المباراة', 'value': refereeVal},
    ];

    return ListView(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 24 : 14, vertical: 14),
      children: [
        Container(
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppConfig.borderColor),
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
                          bottom: BorderSide(
                              color: AppConfig.borderColor, width: 0.6)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(row['label'] ?? '',
                        style: const TextStyle(
                            color: AppConfig.textGray,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        row['value'] ?? '',
                        textAlign: TextAlign.left,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color:
                              widget.isDark ? Colors.white : AppConfig.textDark,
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

  Widget _buildTacticalLineupView(Map<String, dynamic> d, bool isWide) {
    final m = _asMap(widget.match);
    final lineups = _extractLineupsSource(d, m);
    final isPredicted = _isPredictedLineup(d, m, lineups);
    final teamData = _extractTeamLineup(lineups, _selectedHomeLineup);
    final starters = _extractMapsByKeys(teamData, [
      'startXI',
      'starters',
      'startingXI',
      'starting_xi',
      'players',
      'lineup',
    ]);
    final bench = _extractMapsByKeys(teamData, [
      'substitutes',
      'bench',
      'subs',
    ]);
    final coachName = _extractCoachName(teamData, lineups);
    final coachPhoto = _extractCoachPhoto(teamData, lineups);
    final formation = _pickFirstNonEmpty([
      teamData['formation'],
      teamData['system'],
      teamData['tactics'],
    ]);

    return ListView(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 24 : 14, vertical: 14),
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(25),
            border: Border.all(color: AppConfig.borderColor),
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
                      m['home']?.toString() ?? 'المضيف',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _selectedHomeLineup
                            ? Colors.white
                            : AppConfig.textGray,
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
                      m['away']?.toString() ?? 'الضيف',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: !_selectedHomeLineup
                            ? Colors.white
                            : AppConfig.textGray,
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
        if (isPredicted) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'تشكيلة متوقعة',
                style: TextStyle(
                  color: Color(0xFF0EA5E9),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (starters.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppConfig.borderColor),
            ),
            child: const Center(
              child: Text(
                'لم تُعلن التشكيلة بعد (رسمية أو متوقعة).',
                style: TextStyle(color: AppConfig.textGray),
              ),
            ),
          )
        else ...[
          _buildPitchWidget(starters, formation),
          const SizedBox(height: 14),
          if (coachName.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppConfig.borderColor),
              ),
              child: Row(
                children: [
                  _playerAvatar(coachPhoto, radius: 22),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('المدرب',
                          style: TextStyle(
                              color: AppConfig.textGray, fontSize: 12)),
                      const SizedBox(height: 2),
                      Text(
                        coachName,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                          color:
                              widget.isDark ? Colors.white : AppConfig.textDark,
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
                color: widget.isDark ? Colors.white : AppConfig.textDark,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppConfig.borderColor),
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
                              bottom: BorderSide(
                                  color: AppConfig.borderColor, width: 0.6)),
                    ),
                    child: Row(
                      children: [
                        _playerAvatar(b['photo']?.toString(),
                            radius: 18, iconSize: 18),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 26,
                          child: Text(
                            b['number']?.toString() ?? '',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppConfig.primaryBlue,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            b['name']?.toString() ?? '',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: widget.isDark
                                  ? Colors.white
                                  : AppConfig.textDark,
                            ),
                          ),
                        ),
                        if (_pickFirstNonEmpty([b['rating']]).isNotEmpty)
                          _ratingBadge(_pickFirstNonEmpty([b['rating']])),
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

  Widget _buildPitchWidget(
    List> starters,
    String formation,
  ) {
    final rows = _groupPlayersIntoRows(starters, formation);

    return Container(
      constraints: const BoxConstraints(minHeight: 430),
      decoration: BoxDecoration(
        color: const Color(0xFF3B7A57),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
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
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: rows.map((rowPlayers) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: rowPlayers
                        .map((p) => Flexible(child: _buildPlayerNode(p)))
                        .toList(),
                  ),
                );
              }).toList(),
            ),
          ),
          if (formation.isNotEmpty)
            Positioned(
              bottom: 10,
              right: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  formation,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<List>> _groupPlayersIntoRows(
    List> starters,
    String formation,
  ) {
    if (starters.isEmpty) return const [];

    final parts = formation
        .split('-')
        .map((s) => int.tryParse(s.trim()) ?? 0)
        .where((n) => n > 0)
        .toList();

    final gkList = starters
        .where((p) => p['position'] == 1 || p['isGoalkeeper'] == true)
        .toList();
    final gk = gkList.isNotEmpty ? [gkList.first] : [starters.first];

    final gkId = gk.first['id']?.toString() ?? '';
    final outfield = starters.where((p) {
      final pId = p['id']?.toString() ?? '';
      if (gkId.isNotEmpty && pId.isNotEmpty) return pId != gkId;
      return !identical(p, gk.first);
    }).toList();

    if (parts.isNotEmpty && outfield.length >= 10) {
      final List<List>> lines = [gk];
      int cursor = 0;
      for (final count in parts) {
        if (cursor >= outfield.length) break;
        final int end = (cursor + count) > outfield.length
            ? outfield.length
            : (cursor + count);
        lines.add(outfield.sublist(cursor, end));
        cursor = end;
      }
      if (cursor < outfield.length) {
        lines.add(outfield.sublist(cursor));
      }
      return lines.reversed.toList();
    }

    if (outfield.length >= 10) {
      return [
        outfield.sublist(7, 10),
        outfield.sublist(4, 7),
        outfield.sublist(0, 4),
        gk,
      ];
    }
    return [starters];
  }

  Widget _buildPlayerNode(Map<String, dynamic> p) {
    final name = p['name']?.toString() ?? '';
    final parts = name.split(RegExp(r'\s+'));
    final shortName =
        parts.length > 2 ? '${parts.first} ${parts.last}' : name;
    final number = p['number']?.toString() ?? '';
    final rating = _pickFirstNonEmpty([p['rating']]);
    final photo = p['photo']?.toString() ?? '';
    final hasGoal = p['hasGoal'] == true;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 56,
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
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
                          headers: AppConfig.imageHeaders,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.person,
                            color: Color(0xFF475569),
                            size: 24,
                          ),
                        )
                      : const Icon(Icons.person,
                          color: Color(0xFF475569), size: 24),
                ),
                if (number.isNotEmpty)
                  Positioned(
                    top: 0,
                    right: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        number,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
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
              fontSize: 10,
              fontWeight: FontWeight.bold,
              shadows: [
                Shadow(color: Colors.black87, blurRadius: 3),
              ],
            ),
          ),
        ],
      ),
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
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildStatsView(Map<String, dynamic> d, bool isWide) {
    final stats = _asList(d['stats']).whereType().map(_asMap).toList();
    if (stats.isEmpty) {
      return const Center(
        child: Text('لا تتوفر إحصائيات لهذه المباراة حالياً.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 24 : 14, vertical: 14),
      itemCount: stats.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, idx) {
        final s = stats[idx];
        final hStr = s['home']?.toString() ?? '0';
        final aStr = s['away']?.toString() ?? '0';
        final hNum = double.tryParse(hStr.replaceAll('%', '').trim()) ?? 0.0;
        final aNum = double.tryParse(aStr.replaceAll('%', '').trim()) ?? 0.0;
        final total = (hNum + aNum) == 0 ? 1.0 : (hNum + aNum);
        final hRatio = (hNum / total).clamp(0.05, 0.95);

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppConfig.borderColor),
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
                      style: const TextStyle(
                          color: AppConfig.textGray, fontSize: 12.5)),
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
                        child: Container(color: AppConfig.primaryBlue),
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

  Widget _buildH2HView(Map<String, dynamic> d, bool isWide) {
    final h2h = _extractMapsByKeys(d, [
      'h2h',
      'headToHead',
      'head_to_head',
      'previousMatches',
    ]);
    if (h2h.isEmpty) {
      return const Center(
        child: Text('لا تتوفر سجلات مواجهات سابقة حالياً.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 24 : 14, vertical: 14),
      itemCount: h2h.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final item = h2h[idx];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppConfig.borderColor),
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
                      '${item['scoreHome'] ?? 0} - ${item['scoreAway'] ?? 0}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                    Text(
                      item['date']?.toString() ?? '',
                      style: const TextStyle(
                          color: AppConfig.textGray, fontSize: 10),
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

  Widget _buildMiniStandingsView(bool isWide) {
    final standings = widget.leagueStandings
        .whereType()
        .map((e) => _asMap(e))
        .toList();

    standings.sort((a, b) {
      final ra = int.tryParse(a['rank']?.toString().trim() ?? '') ?? 9999;
      final rb = int.tryParse(b['rank']?.toString().trim() ?? '') ?? 9999;
      return ra.compareTo(rb);
    });

    if (standings.isEmpty) {
      return const Center(
        child: Text('لا يتوفر جدول ترتيب لهذه البطولة.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }

    final m = _asMap(widget.match);
    final homeName = (m['home'] ?? '').toString().trim();
    final awayName = (m['away'] ?? '').toString().trim();

    return ListView(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 24 : 14, vertical: 14),
      children: [
        Container(
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppConfig.borderColor),
          ),
          child: Column(
            children: standings.asMap().entries.map((entry) {
              final isLast = entry.key == standings.length - 1;
              final r = entry.value;
              final teamName = (r['team'] ?? '').toString().trim();
              final isMatchTeam = (homeName.isNotEmpty && teamName == homeName) ||
                  (awayName.isNotEmpty && teamName == awayName);

              return Container(
                decoration: BoxDecoration(
                  color: isMatchTeam
                      ? AppConfig.primaryBlue.withValues(alpha: 0.08)
                      : null,
                  border: isLast
                      ? null
                      : const Border(
                          bottom: BorderSide(
                              color: AppConfig.borderColor, width: 0.6)),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text('${r['rank'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    Expanded(
                      child: Text(
                        teamName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight:
                              isMatchTeam ? FontWeight.w900 : FontWeight.bold,
                          color: isMatchTeam ? AppConfig.primaryBlue : null,
                        ),
                      ),
                    ),
                    Text('لعب ${r['played'] ?? 0}  •  ',
                        style: const TextStyle(
                            color: AppConfig.textGray, fontSize: 12)),
                    Text('${r['points'] ?? 0} نقطة',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppConfig.primaryBlue)),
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
      ..color = Colors.white.withValues(alpha: 0.28)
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
