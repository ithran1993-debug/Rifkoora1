import 'dart:convert';
import 'package:http/http.dart' as http;
import 'app_config.dart';

typedef JsonMap = Map<String, dynamic>;

class ApiService {
  static List<dynamic> _cachedAllMatches = <dynamic>[];

  static Map<dynamic, dynamic>? _asMap(dynamic value) {
    if (value is Map) return Map<dynamic, dynamic>.from(value);
    return null;
  }

  static int? _tryParseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    final s = value.toString().trim();
    if (s.isEmpty) return null;
    return int.tryParse(s);
  }

  static String _normalizeStatusFrom365(Map<dynamic, dynamic> g) {
    final statusGroup = _tryParseInt(g['statusGroup']);
    final statusId = _tryParseInt(g['statusId'] ?? g['status']);
    final statusText = (g['statusText'] ??
            g['shortStatusText'] ??
            g['statusName'] ??
            g['state'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();

    final isEnded = g['isEnded'] == true ||
        g['finished'] == true ||
        statusGroup == 4 ||
        statusId == 4 ||
        statusText.contains('end') ||
        statusText.contains('ft') ||
        statusText.contains('final') ||
        statusText.contains('انته');

    if (isEnded) return 'FT';

    final isLive = g['isLive'] == true ||
        statusGroup == 3 ||
        statusId == 3 ||
        statusText.contains('live') ||
        statusText.contains('ht') ||
        statusText.contains('half') ||
        statusText.contains('مباشر') ||
        statusText.contains('استراحة');

    if (isLive) return 'LIVE';
    return 'NS';
  }

  static void _applyScoreFallbacks(Map<dynamic, dynamic> mMap) {
    int? home = _tryParseInt(
      mMap['scoreHome'] ??
          mMap['homeScore'] ??
          mMap['home_score'] ??
          mMap['goalsHome'] ??
          mMap['homeGoals'],
    );
    int? away = _tryParseInt(
      mMap['scoreAway'] ??
          mMap['awayScore'] ??
          mMap['away_score'] ??
          mMap['goalsAway'] ??
          mMap['awayGoals'],
    );

    final goals = _asMap(mMap['goals']);
    if (goals != null) {
      home ??= _tryParseInt(
          goals['home'] ?? goals['homeScore'] ?? goals['scoreHome']);
      away ??= _tryParseInt(
          goals['away'] ?? goals['awayScore'] ?? goals['scoreAway']);
    }

    final score = _asMap(mMap['score']);
    if (score != null) {
      home ??= _tryParseInt(
          score['home'] ?? score['homeScore'] ?? score['scoreHome']);
      away ??= _tryParseInt(
          score['away'] ?? score['awayScore'] ?? score['scoreAway']);
      final ft = _asMap(score['fullTime'] ?? score['ft'] ?? score['regular']);
      if (ft != null) {
        home ??= _tryParseInt(ft['home'] ?? ft['homeScore']);
        away ??= _tryParseInt(ft['away'] ?? ft['awayScore']);
      }
      final current = _asMap(score['current']);
      if (current != null) {
        home ??= _tryParseInt(current['home']);
        away ??= _tryParseInt(current['away']);
      }
    }

    final result = _asMap(mMap['result']);
    if (result != null) {
      home ??= _tryParseInt(
          result['home'] ?? result['homeScore'] ?? result['scoreHome']);
      away ??= _tryParseInt(
          result['away'] ?? result['awayScore'] ?? result['scoreAway']);
    }

    final homeComp = _asMap(mMap['homeCompetitor'] ?? mMap['homeTeam']);
    final awayComp = _asMap(mMap['awayCompetitor'] ?? mMap['awayTeam']);
    if (homeComp != null) {
      home ??= _tryParseInt(homeComp['score'] ?? homeComp['goals']);
    }
    if (awayComp != null) {
      away ??= _tryParseInt(awayComp['score'] ?? awayComp['goals']);
    }

    final details = _asMap(mMap['details']);
    if (details != null) {
      home ??= _tryParseInt(details['scoreHome'] ?? details['homeScore']);
      away ??= _tryParseInt(details['scoreAway'] ?? details['awayScore']);
      final dScore = _asMap(details['score']);
      if (dScore != null) {
        home ??= _tryParseInt(
            dScore['home'] ?? dScore['scoreHome'] ?? dScore['homeScore']);
        away ??= _tryParseInt(
            dScore['away'] ?? dScore['scoreAway'] ?? dScore['awayScore']);
      }
      final dHome = _asMap(details['homeCompetitor']);
      final dAway = _asMap(details['awayCompetitor']);
      if (dHome != null) home ??= _tryParseInt(dHome['score']);
      if (dAway != null) away ??= _tryParseInt(dAway['score']);
    }

    if (home == null || away == null) {
      final raw = (mMap['scoreText'] ??
              mMap['resultText'] ??
              mMap['ftScore'] ??
              mMap['finalScore'] ??
              mMap['score'] ??
              '')
          .toString()
          .trim();
      final match = RegExp(r'(\d+)\s*[-:]\s*(\d+)').firstMatch(raw);
      if (match != null) {
        home ??= int.tryParse(match.group(1)!);
        away ??= int.tryParse(match.group(2)!);
      }
    }

    if (home != null) mMap['scoreHome'] = home;
    if (away != null) mMap['scoreAway'] = away;
  }

  static DateTime? parseMatchStart(dynamic m) {
    final map = _asMap(m);
    if (map == null) return null;

    final ts = map['timestamp']?.toString().trim() ?? '';
    if (ts.isNotEmpty) {
      final hasZone = ts.endsWith('Z') ||
          ts.contains('+') ||
          RegExp(r'-\d{2}:?\d{2}$').hasMatch(ts);
      final p = DateTime.tryParse(hasZone ? ts : '${ts}Z');
      if (p != null) return p.toUtc();
    }

    final d = map['date']?.toString().trim() ?? '';
    final t = map['time']?.toString().trim() ?? '';
    if (d.isNotEmpty && t.contains(':')) {
      final normalizedTime = t.length == 5 ? '$t:00' : t;
      final localParsed = DateTime.tryParse('$d $normalizedTime');
      if (localParsed != null) return localParsed.toUtc();
    }

    return null;
  }

  static bool isMatchLive(dynamic m) {
    final map = _asMap(m);
    if (map == null) return false;

    final st = (map['status'] ?? '').toString().trim().toUpperCase();
    if (const {'FT', 'AET', 'PEN', 'FINISHED', 'ENDED', 'FINAL', 'CLOSED'}
        .contains(st)) {
      return false;
    }
    if (const {'LIVE', '1H', '2H', 'HT', 'ET', 'PEN_LIVE'}.contains(st)) {
      return true;
    }
    if (st == 'NS' || st.isEmpty) {
      final start = parseMatchStart(map);
      if (start != null) {
        final diff = DateTime.now().toUtc().difference(start);
        if (diff.inSeconds >= 0 && diff.inMinutes <= 125) {
          return true;
        }
      }
    }
    return false;
  }

  static String computeLiveMinute(dynamic m) {
    final map = _asMap(m);
    if (map == null) return '';

    final rawMin = (map['minute'] ?? '').toString().trim();
    if (rawMin.isNotEmpty) return rawMin;

    final start = parseMatchStart(map);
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

  static String toLocalIsoDate(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String getLocalMatchDate(dynamic match, String fallbackDate) {
    final map = _asMap(match);
    if (map == null) return fallbackDate;

    final parsed = parseMatchStart(map);
    if (parsed != null) return toLocalIsoDate(parsed);

    final rawDate = map['date']?.toString().trim() ?? '';
    if (rawDate.isEmpty) return fallbackDate;
    return rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
  }

  static String getLocalMatchTime(dynamic match) {
    final map = _asMap(match);
    if (map == null) return '20:00';

    final parsed = parseMatchStart(map)?.toLocal();
    if (parsed != null) {
      final h = parsed.hour.toString().padLeft(2, '0');
      final m = parsed.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }

    final rawTime = map['time']?.toString().trim() ?? '';
    return rawTime.isNotEmpty ? rawTime : '20:00';
  }

  static String resolveNewsImage(dynamic item) {
    final map = _asMap(item);
    if (map == null) return '';

    final raw = (map['image'] ??
            map['img'] ??
            map['imageUrl'] ??
            map['photo'] ??
            '')
        .toString()
        .trim();
    if (raw.isEmpty) return '';
    if (raw.startsWith('//')) return 'https:$raw';
    if (raw.startsWith('/')) return '${AppConfig.baseUrl}${raw.substring(1)}';
    if (!raw.startsWith('http')) return '${AppConfig.baseUrl}$raw';
    return raw;
  }

  static Future<Map<dynamic, dynamic>> fetchAppData() async {
    final uri = Uri.parse(
      '${AppConfig.dataUrl}?t=${DateTime.now().millisecondsSinceEpoch}',
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final decoded =
        jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
    final dataMap = _asMap(decoded);
    if (dataMap == null) {
      throw Exception('Invalid app data format');
    }

    if (dataMap['matches'] is List) {
      final matchesList = List<dynamic>.from(dataMap['matches'] as List);
      final todayIso = toLocalIsoDate(DateTime.now());
      for (final rawMatch in matchesList) {
        if (rawMatch is Map) {
          _applyScoreFallbacks(rawMatch);
          _markPastMatchFinishedIfNeeded(rawMatch, todayIso);
        }
      }
      _cachedAllMatches = matchesList;
    }
    return dataMap;
  }

  /// يحدّث النتائج والحالات من 365 لأي تاريخ (اليوم أو أيام سابقة)
  /// [dateIso] بصيغة yyyy-MM-dd
  static Future<bool> pollLiveMatchesFrom365(
    List<dynamic> matches,
    String dateIso,
  ) async {
    _cachedAllMatches = matches;
    for (final rawMatch in matches) {
      if (rawMatch is Map) {
        _applyScoreFallbacks(rawMatch);
        _markPastMatchFinishedIfNeeded(rawMatch, dateIso);
      }
    }

    try {
      final parts = dateIso.split('-');
      if (parts.length != 3) return false;
      final dateParam = '${parts[2]}/${parts[1]}/${parts[0]}';
      final uri =
          Uri.parse('${AppConfig.proxyBaseUrl}/365/today?date=$dateParam');
      final res = await http.get(uri).timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return false;
      final decoded =
          jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
      final jsonMap = _asMap(decoded);
      final games = (jsonMap != null && jsonMap['games'] is List)
          ? jsonMap['games'] as List
          : const <dynamic>[];
      if (games.isEmpty) return false;

      final Map<String, Map<dynamic, dynamic>> gameById = {};
      final Map<String, Map<dynamic, dynamic>> gameByTeams = {};

      for (final g in games) {
        final gMap = _asMap(g);
        if (gMap == null) continue;
        if (gMap['id'] != null) {
          gameById[gMap['id'].toString().trim()] = gMap;
        }
        final hc = _asMap(gMap['homeCompetitor']) ?? const {};
        final ac = _asMap(gMap['awayCompetitor']) ?? const {};
        final hn = (hc['name'] ?? hc['shortName'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
        final an = (ac['name'] ?? ac['shortName'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
        if (hn.isNotEmpty && an.isNotEmpty) {
          gameByTeams['$hn|$an'] = gMap;
        }
      }

      bool changed = false;
      for (final m in matches) {
        if (m is! Map) continue;

        // نحدّث فقط مباريات نفس التاريخ المطلوب
        final matchDate = getLocalMatchDate(m, dateIso);
        if (matchDate != dateIso) continue;

        final id = (m['id'] ?? '').toString().trim();
        final hn = (m['home'] ?? '').toString().trim().toLowerCase();
        final an = (m['away'] ?? '').toString().trim().toLowerCase();
        final g = gameById[id] ?? gameByTeams['$hn|$an'];
        if (g == null) continue;

        final newStatus = _normalizeStatusFrom365(g);
        final homeComp = _asMap(g['homeCompetitor']) ?? const {};
        final awayComp = _asMap(g['awayCompetitor']) ?? const {};
        final newHome = _tryParseInt(homeComp['score'] ?? homeComp['goals']);
        final newAway = _tryParseInt(awayComp['score'] ?? awayComp['goals']);

        // أيام سابقة: حتى لو المصدر ما صنفها FT، لو فيها نتيجة نعتبرها انتهت
        final isPastDay = _isPastIsoDate(dateIso);
        String effectiveStatus = newStatus;
        if (isPastDay &&
            newStatus == 'NS' &&
            newHome != null &&
            newAway != null) {
          effectiveStatus = 'FT';
        }
        if (isPastDay && newStatus == 'LIVE') {
          effectiveStatus = 'FT';
        }

        if (effectiveStatus != 'NS' ||
            (newHome != null && newAway != null)) {
          final newMin = effectiveStatus == 'LIVE'
              ? (g['gameTimeDisplay']?.toString() ??
                  (g['gameTime'] != null ? "${g['gameTime']}'" : 'مباشر'))
              : null;

          bool scoreChanged = false;
          if (newHome != null && m['scoreHome'] != newHome) {
            m['scoreHome'] = newHome;
            scoreChanged = true;
          }
          if (newAway != null && m['scoreAway'] != newAway) {
            m['scoreAway'] = newAway;
            scoreChanged = true;
          }

          if (m['status'] != effectiveStatus ||
              scoreChanged ||
              (newMin != null && m['minute'] != newMin)) {
            m['status'] = effectiveStatus;
            if (newMin != null) {
              m['minute'] = newMin;
            } else if (effectiveStatus == 'FT') {
              m.remove('minute');
            }
            changed = true;
          }
        }
      }
      return changed;
    } catch (_) {
      return false;
    }
  }

  static bool _isPastIsoDate(String dateIso) {
    try {
      final parts = dateIso.split('-');
      if (parts.length != 3) return false;
      final d = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      return d.isBefore(today);
    } catch (_) {
      return false;
    }
  }

  /// لو المباراة في يوم سابق وفيها نتيجة → status = FT
  static void _markPastMatchFinishedIfNeeded(
    Map<dynamic, dynamic> m,
    String selectedDateIso,
  ) {
    final st = (m['status'] ?? '').toString().trim().toUpperCase();
    if (const {
      'FT',
      'AET',
      'PEN',
      'FINISHED',
      'ENDED',
      'FINAL',
      'CLOSED',
      'PST',
      'CANC',
      'SUSP',
    }.contains(st)) {
      return;
    }

    final matchDate = getLocalMatchDate(m, selectedDateIso);
    if (!_isPastIsoDate(matchDate)) return;

    final home = _tryParseInt(m['scoreHome']);
    final away = _tryParseInt(m['scoreAway']);
    if (home != null && away != null) {
      m['status'] = 'FT';
      m.remove('minute');
    }
  }

  static List<JsonMap> _extractStatsList(dynamic rawStats) {
    final List<JsonMap> out = [];

    void addStat(dynamic item) {
      final sMap = _asMap(item);
      if (sMap == null) return;

      if (sMap['statistics'] is List) {
        for (final sub in (sMap['statistics'] as List)) {
          addStat(sub);
        }
        return;
      }
      if (sMap['groups'] is List) {
        for (final g in (sMap['groups'] as List)) {
          addStat(g);
        }
        return;
      }
      if (sMap['statisticsItems'] is List) {
        for (final sub in (sMap['statisticsItems'] as List)) {
          addStat(sub);
        }
        return;
      }
      if (sMap['items'] is List) {
        for (final sub in (sMap['items'] as List)) {
          addStat(sub);
        }
        return;
      }

      final title = (sMap['name'] ??
              sMap['title'] ??
              sMap['typeName'] ??
              sMap['key'] ??
              sMap['label'] ??
              '')
          .toString()
          .trim();
      if (title.isEmpty) return;

      final home = sMap['homeValue'] ??
          sMap['home'] ??
          sMap['valueHome'] ??
          sMap['homeScore'] ??
          sMap['value1'] ??
          '0';
      final away = sMap['awayValue'] ??
          sMap['away'] ??
          sMap['valueAway'] ??
          sMap['awayScore'] ??
          sMap['value2'] ??
          '0';

      out.add({
        'title': title,
        'home': home.toString(),
        'away': away.toString(),
      });
    }

    if (rawStats is List) {
      for (final s in rawStats) {
        addStat(s);
      }
    } else if (rawStats is Map) {
      addStat(rawStats);
    }

    return out;
  }

  static List<JsonMap> _extractH2hList(
    dynamic json,
    dynamic g,
    dynamic currentMatch,
  ) {
    final jsonMap = _asMap(json);
    final gMap = _asMap(g);
    final currentMap = _asMap(currentMatch);

    List<dynamic> rawH2h = const <dynamic>[];

    void tryList(dynamic candidate) {
      if (rawH2h.isNotEmpty) return;
      if (candidate is List && candidate.isNotEmpty) {
        rawH2h = candidate;
      }
    }

    void tryMapGames(dynamic candidate) {
      if (rawH2h.isNotEmpty) return;
      final m = _asMap(candidate);
      if (m == null) return;
      tryList(m['games']);
      tryList(m['matches']);
      tryList(m['history']);
      tryList(m['previousMeetings']);
      tryList(m['h2hGames']);
    }

    tryMapGames(jsonMap?['h2h']);
    tryMapGames(jsonMap?['headToHead']);
    tryMapGames(jsonMap?['head_to_head']);
    tryList(jsonMap?['games']);
    tryList(jsonMap?['h2h']);
    tryList(jsonMap?['headToHead']);

    tryMapGames(gMap?['h2h']);
    tryMapGames(gMap?['headToHead']);
    tryMapGames(gMap?['head_to_head']);
    tryList(gMap?['h2hGames']);
    tryList(gMap?['previousGames']);

    final dataMap = _asMap(jsonMap?['data']);
    if (dataMap != null) {
      tryMapGames(dataMap['h2h']);
      tryMapGames(dataMap['headToHead']);
      tryList(dataMap['games']);
    }

    if (rawH2h.isNotEmpty) {
      final List<JsonMap> result = [];
      for (final hg in rawH2h.take(12)) {
        final hgMap = _asMap(hg);
        if (hgMap == null) continue;

        final hc = _asMap(hgMap['homeCompetitor']) ??
            _asMap(hgMap['home']) ??
            _asMap(hgMap['homeTeam']) ??
            const {};
        final ac = _asMap(hgMap['awayCompetitor']) ??
            _asMap(hgMap['away']) ??
            _asMap(hgMap['awayTeam']) ??
            const {};

        String dateStr = '';
        final startTime = (hgMap['startTime'] ??
                hgMap['start'] ??
                hgMap['date'] ??
                hgMap['matchDate'] ??
                '')
            .toString();
        if (startTime.contains('T')) {
          dateStr = startTime.split('T').first;
        } else if (startTime.length >= 10) {
          dateStr = startTime.substring(0, 10);
        } else {
          dateStr = startTime;
        }

        final homeName =
            (hc['name'] ?? hc['shortName'] ?? hgMap['homeName'] ?? '').toString();
        final awayName =
            (ac['name'] ?? ac['shortName'] ?? hgMap['awayName'] ?? '').toString();
        if (homeName.isEmpty && awayName.isEmpty) continue;

        result.add({
          'home': homeName,
          'away': awayName,
          'scoreHome': hc['score'] ?? hgMap['scoreHome'] ?? hgMap['homeScore'] ?? 0,
          'scoreAway': ac['score'] ?? hgMap['scoreAway'] ?? hgMap['awayScore'] ?? 0,
          'date': dateStr,
        });
      }
      if (result.isNotEmpty) return result;
    }

    final hName = (currentMap?['home'] ?? '').toString().trim();
    final aName = (currentMap?['away'] ?? '').toString().trim();
    if (hName.isNotEmpty && aName.isNotEmpty && _cachedAllMatches.isNotEmpty) {
      final past = _cachedAllMatches.where((item) {
        final itemMap = _asMap(item);
        if (itemMap == null) return false;
        if (itemMap['id']?.toString() == currentMap?['id']?.toString()) {
          return false;
        }
        final st = (itemMap['status'] ?? '').toString().toUpperCase();
        if (st != 'FT' &&
            st != 'FINISHED' &&
            st != 'AET' &&
            st != 'PEN' &&
            st != 'ENDED') {
          return false;
        }
        final ih = (itemMap['home'] ?? '').toString().trim();
        final ia = (itemMap['away'] ?? '').toString().trim();
        return (ih == hName && ia == aName) || (ih == aName && ia == hName);
      }).toList();

      return past.take(8).map((pm) {
        final pmMap = _asMap(pm) ?? const {};
        final rawDate = (pmMap['date'] ?? '').toString();
        return <String, dynamic>{
          'home': pmMap['home'] ?? '',
          'away': pmMap['away'] ?? '',
          'scoreHome': pmMap['scoreHome'] ?? 0,
          'scoreAway': pmMap['scoreAway'] ?? 0,
          'date': rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate,
        };
      }).toList();
    }

    return [];
  }

  static JsonMap _parseLineupData(
    Map<dynamic, dynamic> comp,
    Map<dynamic, Map<dynamic, dynamic>> membersMap,
    Set<dynamic> scorersIds,
  ) {
    final lineupObj = _asMap(comp['lineups']) ?? _asMap(comp['lineup']) ?? comp;
    final formation =
        (lineupObj['formation'] ?? lineupObj['formationName'] ?? '').toString();

    final members = lineupObj['members'] is List
        ? lineupObj['members'] as List
        : (comp['members'] is List ? comp['members'] as List : const []);

    final List<JsonMap> starters = [];
    final List<JsonMap> bench = [];
    JsonMap? coach;

    final rawCoach = _asMap(lineupObj['coach']) ??
        _asMap(comp['coach']) ??
        _asMap(lineupObj['manager']) ??
        _asMap(comp['manager']);
    if (rawCoach != null) {
      final cid = rawCoach['id'];
      final cInfo = membersMap[cid] ?? const {};
      final cName = (rawCoach['name'] ?? cInfo['name'] ?? '').toString();
      final cAthleteId = rawCoach['athleteId'] ?? cInfo['athleteId'] ?? cid;
      final cDirectImg = (rawCoach['image'] ??
              cInfo['image'] ??
              rawCoach['photo'] ??
              cInfo['photo'] ??
              '')
          .toString()
          .trim();
      if (cName.isNotEmpty) {
        coach = {
          'name': cName,
          'photo': cDirectImg.isNotEmpty
              ? cDirectImg
              : (cAthleteId != null
                  ? 'https://imagecache.365scores.com/image/upload/f_png,w_120,h_120,c_limit,q_auto:eco,dpr_2,d_Athletes:default.png,r_max,c_thumb,g_face,z_0.65/Athletes/$cAthleteId'
                  : ''),
        };
      }
    }

    for (final p in members) {
      final pMap = _asMap(p);
      if (pMap == null) continue;

      final pid = pMap['id'] ?? pMap['playerId'];
      final info = membersMap[pid] ?? const {};

      final pName =
          (info['name'] ?? pMap['name'] ?? pMap['playerName'] ?? '').toString();
      if (pName.isEmpty) continue;

      final jersey = (pMap['jerseyNumber'] ??
              pMap['number'] ??
              info['jerseyNumber'] ??
              info['number'] ??
              '')
          .toString();

      final rating =
          (pMap['ranking'] ?? pMap['rating'] ?? info['ranking'] ?? '').toString();

      int pos = 0;
      final pPos = pMap['position'] ?? pMap['formationPosition'];
      final iPos = info['position'] ?? info['formationPosition'];
      if (pPos is Map) {
        pos = (_asMap(pPos)?['id'] as num?)?.toInt() ?? 0;
      } else if (pPos is num) {
        pos = pPos.toInt();
      } else if (iPos is Map) {
        pos = (_asMap(iPos)?['id'] as num?)?.toInt() ?? 0;
      } else if (iPos is num) {
        pos = iPos.toInt();
      }

      num? pitchX;
      num? pitchY;

      final pitchPos = _asMap(pMap['pitchPosition']) ??
          _asMap(pMap['fieldPosition']) ??
          _asMap(pMap['yardFormation']);

      if (pitchPos != null) {
        pitchX = pitchPos['x'] as num? ??
            pitchPos['fieldSide'] as num? ??
            pitchPos['side'] as num?;
        pitchY = pitchPos['y'] as num? ??
            pitchPos['line'] as num? ??
            pitchPos['fieldLine'] as num? ??
            pitchPos['fieldPosition'] as num?;
      }

      if (pitchX == null || pitchY == null) {
        final formObj =
            _asMap(pMap['formation']) ?? _asMap(pMap['yardFormation']);
        if (formObj != null) {
          pitchX ??= formObj['fieldSide'] as num? ?? formObj['x'] as num?;
          pitchY ??= formObj['line'] as num? ?? formObj['y'] as num?;
        }
      }

      final athleteId = info['athleteId'] ?? pMap['athleteId'] ?? pid;
      final directImg = (info['image'] ??
              pMap['image'] ??
              info['photo'] ??
              pMap['photo'] ??
              '')
          .toString()
          .trim();

      final photoUrl = directImg.isNotEmpty
          ? directImg
          : (athleteId != null
              ? 'https://imagecache.365scores.com/image/upload/f_png,w_120,h_120,c_limit,q_auto:eco,dpr_2,d_Athletes:default.png,r_max,c_thumb,g_face,z_0.65/Athletes/$athleteId'
              : '');

      final JsonMap item = {
        'id': pid,
        'number': jersey,
        'name': pName,
        'rating': rating,
        'position': pos,
        'pitchX': pitchX,
        'pitchY': pitchY,
        'photo': photoUrl,
        'hasGoal': scorersIds.contains(pid),
      };

      final status = (pMap['status'] as num?)?.toInt() ??
          (pMap['statusId'] as num?)?.toInt() ??
          0;

      if (status == 1) {
        starters.add(item);
      } else if (status == 2) {
        bench.add(item);
      } else {
        if (pitchX != null || pitchY != null) {
          starters.add(item);
        } else {
          bench.add(item);
        }
      }
    }

    if (starters.isEmpty && lineupObj['starters'] is List) {
      for (final s in (lineupObj['starters'] as List)) {
        final sMap = _asMap(s);
        if (sMap != null) {
          starters.add(Map<String, dynamic>.from(
              sMap.map((k, v) => MapEntry(k.toString(), v))));
        }
      }
    }
    if (bench.isEmpty && lineupObj['bench'] is List) {
      for (final b in (lineupObj['bench'] as List)) {
        final bMap = _asMap(b);
        if (bMap != null) {
          bench.add(Map<String, dynamic>.from(
              bMap.map((k, v) => MapEntry(k.toString(), v))));
        }
      }
    }
    if (starters.isEmpty && lineupObj['startXI'] is List) {
      for (final s in (lineupObj['startXI'] as List)) {
        final sMap = _asMap(s);
        if (sMap != null) {
          starters.add(Map<String, dynamic>.from(
              sMap.map((k, v) => MapEntry(k.toString(), v))));
        }
      }
    }

    starters.sort((a, b) {
      final posA = (a['position'] as int?) ?? 99;
      final posB = (b['position'] as int?) ?? 99;
      if (posA != posB && posA > 0 && posB > 0) {
        return posA.compareTo(posB);
      }
      final yA = (a['pitchY'] as num?) ?? 0;
      final yB = (b['pitchY'] as num?) ?? 0;
      return yA.compareTo(yB);
    });

    return {
      'formation': formation,
      'starters': starters,
      'bench': bench,
      'coach': coach,
    };
  }

  static Future<void> fetchSingleMatchDetails(dynamic m) async {
    if (m is! Map) return;
    final mMap = m;
    _applyScoreFallbacks(mMap);

    final id = mMap['id']?.toString();
    if (id == null || id.isEmpty) return;

    final existingDetails = _asMap(mMap['details']) ?? const {};
    final existingLineups = _asMap(existingDetails['lineups']);
    final existingHomeLineup = _asMap(existingLineups?['home']);
    final hasManualLineups = existingHomeLineup != null &&
        ((existingHomeLineup['starters'] as List?)?.isNotEmpty == true ||
            (existingHomeLineup['startXI'] as List?)?.isNotEmpty == true);

    final statusUpper = (mMap['status'] ?? 'NS').toString().toUpperCase();
    final isFinishedOrLive = const {
      'LIVE',
      'FT',
      'FINISHED',
      'AET',
      'PEN',
      '1H',
      '2H',
      'HT',
      'ET',
    }.contains(statusUpper);

    if (hasManualLineups && !isFinishedOrLive) {
      return;
    }

    try {
      final uri = Uri.parse('${AppConfig.proxyBaseUrl}/365/match?id=$id');
      final res = await http.get(uri).timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return;
      final decoded =
          jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
      final jsonMap = _asMap(decoded);
      final g = (jsonMap != null && jsonMap['game'] is Map)
          ? _asMap(jsonMap['game'])
          : jsonMap;
      if (g == null) return;

      final homeComp = _asMap(g['homeCompetitor']) ?? const {};
      final awayComp = _asMap(g['awayCompetitor']) ?? const {};
      final homeId = homeComp['id'];

      final apiHome = _tryParseInt(homeComp['score'] ?? homeComp['goals']);
      final apiAway = _tryParseInt(awayComp['score'] ?? awayComp['goals']);
      if (apiHome != null) mMap['scoreHome'] = apiHome;
      if (apiAway != null) mMap['scoreAway'] = apiAway;

      final normalizedStatus = _normalizeStatusFrom365(g);
      if (normalizedStatus != 'NS') {
        mMap['status'] = normalizedStatus;
        if (normalizedStatus == 'LIVE') {
          mMap['minute'] = g['gameTimeDisplay']?.toString() ??
              (g['gameTime'] != null ? "${g['gameTime']}'" : mMap['minute']);
        } else if (normalizedStatus == 'FT') {
          mMap.remove('minute');
        }
      }

      _applyScoreFallbacks(mMap);

      final venueMap = _asMap(g['venue']);
      final venue = venueMap?['name']?.toString() ?? '';
      if (venue.isNotEmpty) mMap['stadium'] = venue;

      String referee = '';
      if (g['officials'] is List && (g['officials'] as List).isNotEmpty) {
        final firstOfficial = _asMap((g['officials'] as List).first);
        referee = firstOfficial?['name']?.toString() ?? '';
      }
      final roundName = g['roundName']?.toString() ?? '';

      final membersList =
          g['members'] is List ? g['members'] as List : const [];
      final Map<dynamic, Map<dynamic, dynamic>> membersMap = {};
      for (final mem in membersList) {
        final memMap = _asMap(mem);
        if (memMap != null && memMap['id'] != null) {
          membersMap[memMap['id']] = memMap;
        }
      }

      final rawEvents = g['events'] is List ? g['events'] as List : const [];
      final scorersIds = <dynamic>{};
      final List<JsonMap> mappedEvents = [];

      for (final e in rawEvents) {
        final eMap = _asMap(e);
        if (eMap == null) continue;
        final eventTypeMap = _asMap(eMap['eventType']);
        final typeName =
            (eventTypeMap?['name'] ?? eMap['typeName'] ?? '').toString();
        final typeId = (eventTypeMap?['id'] as num?)?.toInt() ??
            (eMap['typeId'] as num?)?.toInt() ??
            0;

        final isRed = typeId == 3 ||
            typeName.contains('حمراء') ||
            typeName.toLowerCase().contains('red');
        final isCard = isRed ||
            typeId == 2 ||
            typeName.contains('بطاقة') ||
            typeName.toLowerCase().contains('card') ||
            typeName.toLowerCase().contains('yellow');
        final isSub = typeId == 1000 ||
            typeName.contains('تبديل') ||
            typeName.toLowerCase().contains('sub') ||
            typeName.toLowerCase().contains('substitution');

        final pId = eMap['playerId'] ?? eMap['athleteId'];
        final pName = membersMap[pId]?['name']?.toString() ??
            (eMap['playerName']?.toString() ??
                eMap['name']?.toString() ??
                '');

        if (!isCard && !isSub && pId != null) {
          scorersIds.add(pId);
        }

        mappedEvents.add({
          'time': eMap['gameTimeDisplay'] ??
              (eMap['gameTime'] != null ? "${eMap['gameTime']}'" : ''),
          'type': isSub
              ? 'sub'
              : (isCard ? (isRed ? 'red_card' : 'yellow_card') : 'goal'),
          'player': pName,
          'playerId': pId,
          'isHome': eMap['competitorId'] == homeId,
        });
      }

      List<JsonMap> mappedStats = _extractStatsList(
          g['statistics'] ??
              g['stats'] ??
              jsonMap?['statistics'] ??
              jsonMap?['stats']);
      List<JsonMap> mappedH2h = _extractH2hList(jsonMap, g, mMap);

      if (mappedStats.isEmpty) {
        try {
          final statsUri =
              Uri.parse('${AppConfig.proxyBaseUrl}/365/stats?id=$id');
          final sRes =
              await http.get(statsUri).timeout(const Duration(seconds: 8));
          if (sRes.statusCode == 200) {
            final sDecoded =
                jsonDecode(utf8.decode(sRes.bodyBytes, allowMalformed: true));
            final sMap = _asMap(sDecoded) ?? const {};

            dynamic rawS = sMap['statistics'] ??
                sMap['stats'] ??
                sMap['matchStatistics'];
            rawS ??= _asMap(sMap['game'])?['statistics'] ??
                _asMap(sMap['game'])?['stats'];
            if (rawS == null && sMap['games'] is List) {
              final gamesList = sMap['games'] as List;
              if (gamesList.isNotEmpty) {
                final firstGame = _asMap(gamesList.first);
                rawS = firstGame?['statistics'] ?? firstGame?['stats'];
              }
            }
            rawS ??= _asMap(sMap['data'])?['statistics'] ??
                _asMap(sMap['data'])?['stats'] ??
                _asMap(sMap['data']);
            rawS ??= sMap;

            mappedStats = _extractStatsList(rawS);
          }
        } catch (_) {}
      }

      if (mappedH2h.isEmpty) {
        try {
          final h2hUri = Uri.parse('${AppConfig.proxyBaseUrl}/365/h2h?id=$id');
          final hRes =
              await http.get(h2hUri).timeout(const Duration(seconds: 8));
          if (hRes.statusCode == 200) {
            final hDecoded =
                jsonDecode(utf8.decode(hRes.bodyBytes, allowMalformed: true));
            mappedH2h = _extractH2hList(_asMap(hDecoded), g, mMap);
            if (mappedH2h.isEmpty) {
              mappedH2h = _extractH2hList(hDecoded, null, mMap);
            }
          }
        } catch (_) {}
      }

      var parsedHomeLineup =
          _parseLineupData(homeComp, membersMap, scorersIds);
      var parsedAwayLineup =
          _parseLineupData(awayComp, membersMap, scorersIds);

      if ((parsedHomeLineup['starters'] as List).isEmpty && isFinishedOrLive) {
        try {
          final lineupsUri =
              Uri.parse('${AppConfig.proxyBaseUrl}/365/lineups?id=$id');
          final lRes =
              await http.get(lineupsUri).timeout(const Duration(seconds: 8));
          if (lRes.statusCode == 200) {
            final lDecoded =
                jsonDecode(utf8.decode(lRes.bodyBytes, allowMalformed: true));
            final lMap = _asMap(lDecoded) ?? const {};

            final lHome = _asMap(lMap['home']) ??
                _asMap(lMap['homeTeam']) ??
                _asMap(lMap['homeCompetitor']) ??
                const {};
            final lAway = _asMap(lMap['away']) ??
                _asMap(lMap['awayTeam']) ??
                _asMap(lMap['awayCompetitor']) ??
                const {};

            if (lHome.isNotEmpty) {
              parsedHomeLineup =
                  _parseLineupData(lHome, membersMap, scorersIds);
            }
            if (lAway.isNotEmpty) {
              parsedAwayLineup =
                  _parseLineupData(lAway, membersMap, scorersIds);
            }
          }
        } catch (_) {}
      }

      mMap['details'] = <String, dynamic>{
        'stadium':
            venue.isNotEmpty ? venue : (existingDetails['stadium'] ?? ''),
        'referee':
            referee.isNotEmpty ? referee : (existingDetails['referee'] ?? ''),
        'round':
            roundName.isNotEmpty ? roundName : (existingDetails['round'] ?? ''),
        'events': mappedEvents.isNotEmpty
            ? mappedEvents
            : (existingDetails['events'] ?? const []),
        'stats': mappedStats.isNotEmpty
            ? mappedStats
            : (existingDetails['stats'] ?? const []),
        'h2h': mappedH2h.isNotEmpty
            ? mappedH2h
            : (existingDetails['h2h'] ?? const []),
        'lineups': (parsedHomeLineup['starters'] as List).isNotEmpty
            ? <String, dynamic>{
                'home': parsedHomeLineup,
                'away': parsedAwayLineup,
              }
            : (existingDetails['lineups'] ??
                <String, dynamic>{
                  'home': parsedHomeLineup,
                  'away': parsedAwayLineup,
                }),
      };
    } catch (_) {}
  }
}
