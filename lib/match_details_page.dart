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
                                  (!isLive && status == 'NS' && !hasScore)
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
                                    color: isLive
                                        ? const Color(0xFF451419)
                                        : Colors.white12,
                                    borderRadius: BorderRadius.circular(14),
                                    border: isLive
                                        ? Border.all(
                                            color: Colors.redAccent
                                                .withValues(alpha: 0.5))
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isLive) ...[
                                        const Icon(Icons.circle,
                                            size: 8, color: Colors.redAccent),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(
                                        isLive
                                            ? (widget.liveMinute.isNotEmpty
                                                ? widget.liveMinute
                                                : 'مباشر')
                                            : (status == 'FT'
                                                ? 'انتهت'
                                                : 'لم تبدأ'),
                                        style: TextStyle(
                                          color: isLive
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
                                        "${gm['time'] ?? ''} ${gm['player'] ?? ''}",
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
    final events =
        _asList(d['events']).whereType().map(_asMap).toList();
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
                        "${e['player'] ?? ''} ${e['time'] ?? ''}",
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: widget.isDark ? Colors.white : Colors.black87,
                          fontSize: 13,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(icon, style: const TextStyle(fontSize: 16)),
              ),
              Expanded(
                child: !isHome
                    ? Text(
                        "${e['time'] ?? ''} ${e['player'] ?? ''}",
                        textAlign: TextAlign.left,
                        style: TextStyle(
                          color: widget.isDark ? Colors.white : Colors.black87,
                          fontSize: 13,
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

  Widget _buildMatchInfoView(Map<String, dynamic> d, bool isWide) {
    final m = _asMap(widget.match);
    final info = _asMap(d['info']).isNotEmpty ? _asMap(d['info']) : d;
    final status = _normalizeStatus(m);

    final rows = <MapEntry<String, String>>[
      MapEntry(
        'البطولة',
        _pickFirstNonEmpty([m['league'], d['league']], fallback: 'غير متوفر'),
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
          [info['venue'], info['stadium'], m['venue'], d['venue']],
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
      MapEntry(
        'القناة الناقلة',
        _pickFirstNonEmpty(
          [info['tv'], info['channel'], info['broadcast'], m['tv']],
          fallback: 'غير متوفر',
        ),
      ),
    ];

    return ListView.separated(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 24 : 14, vertical: 14),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final item = rows[i];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppConfig.borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                item.key,
                style: const TextStyle(color: AppConfig.textGray, fontSize: 13),
              ),
              Flexible(
                child: Text(
                  item.value,
                  textAlign: TextAlign.left,
                  style: TextStyle(
                    color: widget.isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTacticalLineupView(Map<String, dynamic> d, bool isWide) {
    final m = _asMap(widget.match);
    final lineups = _extractLineupsSource(d, m);
    final isPredicted = _isPredictedLineup(d, m, lineups);
    final teamData = _extractTeamLineup(lineups, _selectedHomeLineup);
    final players = _extractMapsByKeys(
      teamData,
      const ['startXI', 'startingXI', 'lineup', 'players'],
    );
    final coachName = _extractCoachName(teamData, lineups);
    final coachPhoto = _extractCoachPhoto(teamData, lineups);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () => setState(() => _selectedHomeLineup = true),
                  child: Text(
                      _pickFirstNonEmpty([m['home']], fallback: 'المضيف')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => setState(() => _selectedHomeLineup = false),
                  child: Text(
                      _pickFirstNonEmpty([m['away']], fallback: 'الضيف')),
                ),
              ),
            ],
          ),
        ),
        if (isPredicted)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('تشكيلة متوقعة',
                style: TextStyle(color: Colors.amber, fontSize: 12)),
          ),
        if (coachName.isNotEmpty)
          ListTile(
            leading: _playerAvatar(coachPhoto, radius: 18, iconSize: 18),
            title: Text(coachName),
            subtitle: const Text('المدرب'),
          ),
        Expanded(
          child: players.isEmpty
              ? const Center(child: Text('لا توجد تشكيلة متاحة.'))
              : ListView.builder(
                  itemCount: players.length,
                  itemBuilder: (_, i) {
                    final p = players[i];
                    return ListTile(
                      leading: _playerAvatar(p['photo']?.toString()),
                      title: Text(p['name']?.toString() ?? 'لاعب'),
                      subtitle: Text(p['pos']?.toString() ?? ''),
                      trailing: Text(p['number']?.toString() ?? ''),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildStatsView(Map<String, dynamic> d, bool isWide) {
    return const Center(
      child: Text('الإحصائيات غير متوفرة حالياً.',
          style: TextStyle(color: AppConfig.textGray)),
    );
  }

  Widget _buildH2HView(Map<String, dynamic> d, bool isWide) {
    return const Center(
      child: Text('المواجهات المباشرة غير متوفرة حالياً.',
          style: TextStyle(color: AppConfig.textGray)),
    );
  }

  Widget _buildMiniStandingsView(bool isWide) {
    if (widget.leagueStandings.isEmpty) {
      return const Center(
        child: Text('جدول الترتيب غير متوفر حالياً.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }
    return ListView.builder(
      itemCount: widget.leagueStandings.length,
      itemBuilder: (_, i) {
        final row = _asMap(widget.leagueStandings[i]);
        return ListTile(
          leading: Text('${i + 1}'),
          title: Text(row['team']?.toString() ?? row['name']?.toString() ?? ''),
          trailing:
              Text(row['pts']?.toString() ?? row['points']?.toString() ?? ''),
        );
      },
    );
  }
}
