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

  // ألوان موحدة مع التصميم الجديد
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

  int? _tryParseScore(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    final s = value.toString().trim();
    if (s.isEmpty || s == '-' || s.toLowerCase() == 'null') return null;
    // أحياناً تجي "1-" أو "1 "
    final cleaned = s.replaceAll(RegExp(r'[^0-9-]'), '');
    final m = RegExp(r'^-?\d+').firstMatch(cleaned);
    if (m != null) return int.tryParse(m.group(0)!);
    return int.tryParse(s);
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
      'ENDED',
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
    // لا نعتبر وجود أرقام نتيجة = انتهت، لأن بعض المصادر ترسل 0-0 قبل البداية
    return raw.isEmpty ? 'NS' : raw;
  }

  String _positionLabel(dynamic pos) {
    if (pos == null) return '';
    if (pos is String) {
      final s = pos.trim();
      if (s.isEmpty || s.toLowerCase() == 'null') return '';
      // لو جاء نص جاهز نرجعه
      if (int.tryParse(s) == null) return s;
    }
    final id = int.tryParse(pos.toString()) ?? 0;
    switch (id) {
      case 1:
        return 'حارس';
      case 2:
        return 'مدافع';
      case 3:
        return 'وسط';
      case 4:
        return 'مهاجم';
      default:
        return id > 0 ? 'مركز $id' : '';
    }
  }

  List<Map<String, dynamic>> _extractMapsByKeys(
    Map<String, dynamic> source,
    List<String> keys,
  ) {
    for (final key in keys) {
      final val = source[key];
      if (val is List && val.isNotEmpty) {
        return val
            .whereType<Map>()
            .map((e) => _normalizePlayerMap(_asMap(e)))
            .toList();
      }
    }
    return const <Map<String, dynamic>>[];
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
      raw['position'],
    ]);
    final number = _pickFirstNonEmpty([
      p['number'],
      p['jerseyNum'],
      p['shirtNumber'],
      p['jersey'],
      p['jerseyNumber'],
      raw['number'],
      raw['jerseyNumber'],
    ]);
    final photo = _pickFirstNonEmpty([
      p['photo'],
      p['imgUrl'],
      p['image'],
      p['avatar'],
      raw['photo'],
      raw['image'],
    ]);
    final rating = _pickFirstNonEmpty([
      p['rating'],
      p['ranking'],
      raw['rating'],
      raw['ranking'],
    ]);
    final hasGoal = raw['hasGoal'] == true || p['hasGoal'] == true;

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
      'hasGoal': hasGoal,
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
    if (lineups['isPredicted'] == true ||
        lineups['predicted'] == true ||
        lineups['isOfficial'] == false) {
      return true;
    }
    if (lineups['isConfirmed'] == true || lineups['isOfficial'] == true) {
      return false;
    }
    final home = _asMap(lineups['home']);
    final away = _asMap(lineups['away']);
    if (home['isPredicted'] == true || away['isPredicted'] == true) {
      return true;
    }
    if (home['isConfirmed'] == true ||
        away['isConfirmed'] == true ||
        home['isOfficial'] == true ||
        away['isOfficial'] == true) {
      return false;
    }
    if (d['predictedLineups'] is Map || d['predicted_lineups'] is Map) {
      final official = d['lineups'];
      if (official == null ||
          (official is Map && (official as Map).isEmpty)) {
        return true;
      }
    }
    if (m['predictedLineups'] is Map || m['predicted_lineups'] is Map) {
      return true;
    }
    // قبل صافرة البداية غالباً التشكيلة متوقعة
    final st = (m['status'] ?? '').toString().toUpperCase();
    if (st == 'NS' || st == 'TBD' || st == 'SCHEDULED' || st.isEmpty) {
      return true;
    }
    return false;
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
    // نعرض النتيجة فقط إذا المباراة مباشرة أو انتهت
    final showScore = isLive || status == 'FT';
    final homeScoreRaw = m['scoreHome'];
    final awayScoreRaw = m['scoreAway'];
    final homeScore = _tryParseScore(homeScoreRaw);
    final awayScore = _tryParseScore(awayScoreRaw);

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
              // ===== Header =====
              Container(
                color: widget.isDark ? const Color(0xFF0F131C) : Colors.white,
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: Column(
                  children: [
                    // شريط علوي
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

                    // الفرق + النتيجة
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
                                showScore
                                    ? '${homeScore ?? 0} - ${awayScore ?? 0}'
                                    : (widget.localTime.isNotEmpty
                                        ? widget.localTime
                                        : '--:--'),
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
                                      : (status == 'FT'
                                          ? 'انتهت'
                                          : (status == 'HT'
                                              ? 'استراحة'
                                              : 'لم تبدأ')),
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

                    // قائمة الأهداف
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

                    // التبويبات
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

              // ===== Body =====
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
        _asList(d['events']).whereType<Map>().map(_asMap).toList();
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
          [
            info['venue'],
            info['stadium'],
            m['venue'],
            m['stadium'],
            d['venue'],
            d['stadium']
          ],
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

  Widget _buildTacticalLineupView(Map<String, dynamic> d) {
    final m = _asMap(widget.match);
    final lineups = _extractLineupsSource(d, m);
    final isPredicted = _isPredictedLineup(d, m, lineups);
    final teamData = _extractTeamLineup(lineups, _selectedHomeLineup);

    final players = _extractMapsByKeys(
      teamData,
      const ['starters', 'startXI', 'startingXI', 'lineup', 'players'],
    );
    final bench = _extractMapsByKeys(
      teamData,
      const ['bench', 'substitutes', 'subs'],
    );

    final formation = _pickFirstNonEmpty([teamData['formation']]);
    final coachName = _extractCoachName(teamData, lineups);
    final coachPhoto = _extractCoachPhoto(teamData, lineups);

    return Column(
      children: [
        // اختيار الفريق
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

        // الخطة + متوقعة / رسمية
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: Row(
            children: [
              if (formation.isNotEmpty)
                Expanded(
                  child: Text(
                    'الخطة: $formation',
                    style: const TextStyle(
                      color: _gold,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else
                const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isPredicted
                      ? Colors.orange.withValues(alpha: 0.18)
                      : _accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isPredicted ? 'تشكيلة متوقعة' : 'التشكيلة الأساسية',
                  style: TextStyle(
                    color: isPredicted ? Colors.orange.shade300 : _accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),

        // المدرب
        if (coachName.isNotEmpty)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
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

        // القائمة
        Expanded(
          child: (players.isEmpty && bench.isEmpty)
              ? const Center(
                  child: Text(
                    'لا توجد تشكيلة متاحة.',
                    style: TextStyle(color: _muted),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                  children: [
                    if (players.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          isPredicted
                              ? 'التشكيلة المتوقعة'
                              : 'التشكيلة الأساسية',
                          style: const TextStyle(
                            color: _gold,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      ...players.map((p) => _buildPlayerTile(p)),
                    ],
                    if (bench.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'البدلاء',
                          style: TextStyle(
                            color: _muted,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      ...bench.map((p) => _buildPlayerTile(p)),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildPlayerTile(Map<String, dynamic> p) {
    final rating = (p['rating'] ?? '').toString().trim();
    final posLabel = _positionLabel(p['pos'] ?? p['position']);
    final hasGoal = p['hasGoal'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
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
                        style: TextStyle(
                          color: widget.isDark ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (hasGoal) ...[
                      const SizedBox(width: 6),
                      const Text('⚽', style: TextStyle(fontSize: 13)),
                    ],
                  ],
                ),
                if (rating.isNotEmpty &&
                    rating != 'null' &&
                    rating != '0' &&
                    rating != '0.0')
                  Text(
                    'التقييم: $rating',
                    style: const TextStyle(color: _muted, fontSize: 11.5),
                  )
                else if (posLabel.isNotEmpty)
                  Text(
                    posLabel,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
              ],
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
                p['number'].toString(),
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

  Widget _buildStatsView(Map<String, dynamic> d) {
    final stats = _asList(d['stats']).whereType<Map>().map(_asMap).toList();
    if (stats.isEmpty) {
      return const Center(
        child: Text(
          'الإحصائيات غير متوفرة حالياً.',
          style: TextStyle(color: _muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      itemCount: stats.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final s = stats[i];
        final title =
            _pickFirstNonEmpty([s['title'], s['name']], fallback: 'إحصائية');
        final homeVal =
            _pickFirstNonEmpty([s['home'], s['homeValue']], fallback: '0');
        final awayVal =
            _pickFirstNonEmpty([s['away'], s['awayValue']], fallback: '0');

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isDark ? _card : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: widget.isDark ? _border : AppConfig.borderColor),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                child: Text(
                  homeVal,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: widget.isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted, fontSize: 12.5),
                ),
              ),
              SizedBox(
                width: 48,
                child: Text(
                  awayVal,
                  textAlign: TextAlign.left,
                  style: TextStyle(
                    color: widget.isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w800,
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

  Widget _buildH2HView(Map<String, dynamic> d) {
    final h2h = _asList(d['h2h']).whereType<Map>().map(_asMap).toList();
    if (h2h.isEmpty) {
      return const Center(
        child: Text(
          'المواجهات المباشرة غير متوفرة حالياً.',
          style: TextStyle(color: _muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      itemCount: h2h.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final item = h2h[i];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isDark ? _card : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: widget.isDark ? _border : AppConfig.borderColor),
          ),
          child: Column(
            children: [
              if ((item['date'] ?? '').toString().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    item['date'].toString(),
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item['home']?.toString() ?? '',
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      '${item['scoreHome'] ?? 0} - ${item['scoreAway'] ?? 0}',
                      style: const TextStyle(
                        color: _accent,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      item['away']?.toString() ?? '',
                      textAlign: TextAlign.left,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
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
            color: _card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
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
