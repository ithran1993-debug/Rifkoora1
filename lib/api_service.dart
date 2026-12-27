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
    return int.tryParse(value.toString().trim());
  }

  static void _applyScoreFallbacks(Map<dynamic, dynamic> mMap) {
    int? home = _tryParseInt(mMap['scoreHome'] ?? mMap['homeScore']);
    int? away = _tryParseInt(mMap['scoreAway'] ?? mMap['awayScore']);

    final goals = _asMap(mMap['goals']);
    if (goals != null) {
      home ??= _tryParseInt(goals['home']);
      away ??= _tryParseInt(goals['away']);
    }

    final score = _asMap(mMap['score']);
    if (score != null) {
      home ??= _tryParseInt(score['home']);
      away ??= _tryParseInt(score['away']);
      final ft = _asMap(score['fullTime']);
      if (ft != null) {
        home ??= _tryParseInt(ft['home']);
        away ??= _tryParseInt(ft['away']);
      }
    }

    final details = _asMap(mMap['details']);
    final dScore = _asMap(details?['score']);
    if (dScore != null) {
      home ??= _tryParseInt(dScore['home'] ?? dScore['scoreHome']);
      away ??= _tryParseInt(dScore['away'] ?? dScore['scoreAway']);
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

    final st = (map['status'] ?? '').toString().toUpperCase();
    if (const ['LIVE', '1H', '2H', 'HT', 'ET', 'PEN'].contains(st)) {
      return true;
    }
    if (st == 'NS') {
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

  static String _resolveLineupType({
    required String statusUpper,
    required Map<dynamic, dynamic> comp,
    required Map<dynamic, dynamic> lineupObj,
    required List<JsonMap> starters,
  }) {
    final isStartedOrFinished = const [
      'LIVE',
      '1H',
      '2H',
      'HT',
      'ET',
      'PEN',
      'FT',
      'FINISHED',
      'AET',
    ].contains(statusUpper);

    final explicitConfirmed = (lineupObj['isConfirmed'] == true) ||
        (lineupObj['confirmed'] == true) ||
        (comp['lineupConfirmed'] == true) ||
        (lineupObj['status']?.toString().toUpperCase() == 'CONFIRMED') ||
        (lineupObj['type']?.toString().toLowerCase() == 'confirmed');

    if (isStartedOrFinished || explicitConfirmed) {
      return 'confirmed';
    }
    return starters.isNotEmpty ? 'predicted' : 'none';
  }

  static Future> fetchAppData() async {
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
      for (final rawMatch in matchesList) {
        if (rawMatch is Map) {
          _applyScoreFallbacks(rawMatch);
        }
      }
      _cachedAllMatches = matchesList;
    }
    return dataMap;
  }

  static Future<bool> pollLiveMatchesFrom365(
    List<dynamic> matches,
    String todayIso,
  ) async {
    _cachedAllMatches = matches;
    for (final rawMatch in matches) {
      if (rawMatch is Map) {
        _applyScoreFallbacks(rawMatch);
      }
    }

    final hasToday = matches.any(
      (m) => m is Map && getLocalMatchDate(m, todayIso) == todayIso,
    );
    if (!hasToday) return false;

    try {
      final parts = todayIso.split('-');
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

      final Map<String, Map<dynamic, dynamic>> gameMap = {};
      for (final g in games) {
        final gMap = _asMap(g);
        if (gMap != null && gMap['id'] != null) {
          gameMap[gMap['id'].toString()] = gMap;
        }
      }

      bool changed = false;
      for (final m in matches) {
        if (m is! Map) continue;
        final g = gameMap[m['id']?.toString() ?? ''];
        if (g == null) continue;

        final statusGroup = g['statusGroup'];
        final newStatus =
            statusGroup == 3 ? 'LIVE' : (statusGroup == 4 ? 'FT' : 'NS');
        if (newStatus != 'NS') {
          final homeComp = _asMap(g['homeCompetitor']) ?? <dynamic, dynamic>{};
          final awayComp = _asMap(g['awayCompetitor']) ?? <dynamic, dynamic>{};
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
      return changed;
    } catch (_) {
      return false;
    }
  }

  static List<JsonMap> _extractStatsList(dynamic rawStats) {
    if (rawStats is! List) return [];
    final List<JsonMap> out = [];
    for (final s in rawStats) {
      final sMap = _asMap(s);
      if (sMap == null) continue;
      if (sMap['statistics'] is List) {
        for (final sub in (sMap['statistics'] as List)) {
          final subMap = _asMap(sub);
          if (subMap != null) {
            out.add({
              'title': subMap['name'] ?? subMap['title'] ?? '',
              'home': subMap['homeValue'] ?? subMap['home'] ?? '0',
              'away': subMap['awayValue'] ?? subMap['away'] ?? '0',
            });
          }
        }
      } else {
        out.add({
          'title': sMap['name'] ?? sMap['title'] ?? '',
          'home': sMap['homeValue'] ?? sMap['home'] ?? '0',
          'away': sMap['awayValue'] ?? sMap['away'] ?? '0',
        });
      }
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

    List<dynamic> rawH2h = <dynamic>[];
    final jsonH2h = _asMap(jsonMap?['h2h']);
    final gH2h = _asMap(gMap?['headToHead']);

    if (jsonH2h != null && jsonH2h['games'] is List) {
      rawH2h = jsonH2h['games'] as List;
    } else if (jsonMap != null && jsonMap['games'] is List) {
      rawH2h = jsonMap['games'] as List;
    } else if (gMap != null && gMap['h2hGames'] is List) {
      rawH2h = gMap['h2hGames'] as List;
    } else if (gH2h != null && gH2h['games'] is List) {
      rawH2h = gH2h['games'] as List;
    }

    if (rawH2h.isNotEmpty) {
      final List<JsonMap> result = [];
      for (final hg in rawH2h.take(8)) {
        final hgMap = _asMap(hg);
        if (hgMap == null) continue;
        final hc = _asMap(hgMap['homeCompetitor']) ?? <dynamic, dynamic>{};
        final ac = _asMap(hgMap['awayCompetitor']) ?? <dynamic, dynamic>{};
        result.add({
          'home': hc['name'] ?? '',
          'away': ac['name'] ?? '',
          'scoreHome': hc['score'] ?? 0,
          'scoreAway': ac['score'] ?? 0,
          'date': (hgMap['startTime'] ?? '').toString().split('T').first,
        });
      }
      return result;
    }

    final hName = (currentMap?['home'] ?? '').toString().trim();
    final aName = (currentMap?['away'] ?? '').toString().trim();
    if (hName.isNotEmpty && aName.isNotEmpty && _cachedAllMatches.isNotEmpty) {
      final past = _cachedAllMatches.where((item) {
        final itemMap = _asMap(item);
        if (itemMap == null) return false;
        if (itemMap['id'] == currentMap?['id']) return false;
        final st = (itemMap['status'] ?? '').toString().toUpperCase();
        if (st != 'FT') return false;
        final ih = (itemMap['home'] ?? '').toString().trim();
        final ia = (itemMap['away'] ?? '').toString().trim();
        return (ih == hName && ia == aName) || (ih == aName && ia == hName);
      }).toList();

      return past.take(6).map((pm) {
        final pmMap = _asMap(pm) ?? <dynamic, dynamic>{};
        return <String, dynamic>{
          'home': pmMap['home'] ?? '',
          'away': pmMap['away'] ?? '',
          'scoreHome': pmMap['scoreHome'] ?? 0,
          'scoreAway': pmMap['scoreAway'] ?? 0,
          'date': pmMap['date'] ?? '',
        };
      }).toList();
    }

    return [];
  }

  static Future<void> fetchSingleMatchDetails(dynamic m) async {
    if (m is! Map) return;
    final mMap = m;
    _applyScoreFallbacks(mMap);

    final id = mMap['id']?.toString();
    if (id == null || id.isEmpty) return;

    final existingDetails = _asMap(mMap['details']) ?? <dynamic, dynamic>{};
    final existingLineups = _asMap(existingDetails['lineups']);
    final existingHomeLineup = _asMap(existingLineups?['home']);
    final existingHomeConfirmed = existingHomeLineup?['isConfirmed'] == true;

    final statusUpper = (mMap['status'] ?? 'NS').toString().toUpperCase();
    final allowRatings = statusUpper == 'LIVE' ||
        statusUpper == '1H' ||
        statusUpper == '2H' ||
        statusUpper == 'HT' ||
        statusUpper == 'ET' ||
        statusUpper == 'PEN' ||
        statusUpper == 'FT' ||
        statusUpper == 'FINISHED' ||
        statusUpper == 'AET';

    // إذا كانت التشكيلة مؤكدة مسبقاً والمباراة لم تبدأ بعد، نحافظ عليها
    if (existingHomeConfirmed && !allowRatings) {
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

      final homeComp = _asMap(g['homeCompetitor']) ?? <dynamic, dynamic>{};
      final awayComp = _asMap(g['awayCompetitor']) ?? <dynamic, dynamic>{};
      final homeId = homeComp['id'];
      final statusGroup = g['statusGroup'];

      if (statusGroup == 3 || statusGroup == 4) {
        mMap['status'] = statusGroup == 3 ? 'LIVE' : 'FT';
        mMap['scoreHome'] =
            (homeComp['score'] as num?)?.toInt() ?? mMap['scoreHome'] ?? 0;
        mMap['scoreAway'] =
            (awayComp['score'] as num?)?.toInt() ?? mMap['scoreAway'] ?? 0;
        if (statusGroup == 3) {
          mMap['minute'] = g['gameTimeDisplay']?.toString() ?? mMap['minute'];
        }
      }

      final effectiveStatusUpper =
          (mMap['status'] ?? statusUpper).toString().toUpperCase();
      final effectiveAllowRatings = effectiveStatusUpper == 'LIVE' ||
          effectiveStatusUpper == '1H' ||
          effectiveStatusUpper == '2H' ||
          effectiveStatusUpper == 'HT' ||
          effectiveStatusUpper == 'ET' ||
          effectiveStatusUpper == 'PEN' ||
          effectiveStatusUpper == 'FT' ||
          effectiveStatusUpper == 'FINISHED' ||
          effectiveStatusUpper == 'AET';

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
          g['members'] is List ? g['members'] as List : <dynamic>[];
      final Map<dynamic, Map<dynamic, dynamic>> membersMap = {};
      for (final mem in membersList) {
        final memMap = _asMap(mem);
        if (memMap != null && memMap['id'] != null) {
          membersMap[memMap['id']] = memMap;
        }
      }

      final rawEvents =
          g['events'] is List ? g['events'] as List : <dynamic>[];
      final scorersIds = <dynamic>{};
      final List<JsonMap> mappedEvents = [];

      for (final e in rawEvents) {
        final eMap = _asMap(e);
        if (eMap == null) continue;
        final eventTypeMap = _asMap(eMap['eventType']);
        final typeName = (eventTypeMap?['name'] ?? '').toString();
        final typeId = (eventTypeMap?['id'] as num?)?.toInt() ?? 0;
        final isRed = typeId == 3 ||
            typeName.contains('حمراء') ||
            typeName.toLowerCase().contains('red');
        final isCard = isRed ||
            typeId == 2 ||
            typeName.contains('بطاقة') ||
            typeName.toLowerCase().contains('card');
        final isSub = typeId == 1000 ||
            typeName.contains('تبديل') ||
            typeName.toLowerCase().contains('sub');
        final pId = eMap['playerId'];
        final pName = membersMap[pId]?['name']?.toString() ??
            (eMap['playerName']?.toString() ?? '');
        if (!isCard && !isSub && pId != null) {
          scorersIds.add(pId);
        }
        mappedEvents.add({
          'time': eMap['gameTimeDisplay'] ?? "${eMap['gameTime'] ?? ''}'",
          'type': isSub
              ? 'sub'
              : (isCard ? (isRed ? 'red_card' : 'yellow_card') : 'goal'),
          'player': pName,
          'playerId': pId,
          'isHome': eMap['competitorId'] == homeId,
        });
      }

      List<JsonMap> mappedStats =
          _extractStatsList(g['statistics'] ?? jsonMap?['statistics']);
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
            final sMap = _asMap(sDecoded);
            dynamic rawS = sMap?['statistics'];
            if (rawS == null &&
                sMap?['games'] is List &&
                (sMap!['games'] as List).isNotEmpty) {
              final firstGame = _asMap((sMap['games'] as List).first);
              rawS = firstGame?['statistics'];
            }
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
            mappedH2h = _extractH2hList(_asMap(hDecoded), null, mMap);
          }
        } catch (_) {}
      }

      JsonMap parseLineupData(Map<dynamic, dynamic> comp) {
        final lineupObj = _asMap(comp['lineups']) ?? comp;
        final formation = lineupObj['formation']?.toString() ?? '';
        final members = lineupObj['members'] is List
            ? lineupObj['members'] as List
            : <dynamic>[];

        final List<JsonMap> starters = [];
        final List<JsonMap> bench = [];
        JsonMap? coach;

        final rawCoach = _asMap(lineupObj['coach']) ??
            _asMap(comp['coach']) ??
            _asMap(lineupObj['manager']);
        if (rawCoach != null) {
          final cid = rawCoach['id'];
          final cInfo = membersMap[cid] ?? const <dynamic, dynamic>{};
          final cName = (rawCoach['name'] ?? cInfo['name'] ?? '').toString();
          final cAthleteId =
              rawCoach['athleteId'] ?? cInfo['athleteId'] ?? cid;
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

        final lineupType = _resolveLineupType(
          statusUpper: effectiveStatusUpper,
          comp: comp,
          lineupObj: lineupObj,
          starters: starters,
        );
        final isConfirmed = lineupType == 'confirmed';
        final canShowRatings = effectiveAllowRatings && isConfirmed;

        for (final p in members) {
          final pMap = _asMap(p);
          if (pMap == null) continue;
          final pid = pMap['id'];
          final info = membersMap[pid] ?? const <dynamic, dynamic>{};
          final pName =
              info['name']?.toString() ?? (pMap['name']?.toString() ?? '');
          final jersey = pMap['jerseyNumber']?.toString() ??
              (info['jerseyNumber']?.toString() ?? '');
          final rawRating =
              pMap['ranking']?.toString() ?? pMap['rating']?.toString() ?? '';
          final rating = canShowRatings ? rawRating : '';

          int pos = 0;
          final pPos = pMap['position'];
          final iPos = info['position'];
          if (pPos is Map) {
            pos = (_asMap(pPos)?['id'] as num?)?.toInt() ?? 0;
          } else if (pPos is num) {
            pos = pPos.toInt();
          } else if (iPos is Map) {
            pos = (_asMap(iPos)?['id'] as num?)?.toInt() ?? 0;
          } else if (iPos is num) {
            pos = iPos.toInt();
          }

          final pitchPos = _asMap(pMap['pitchPosition']);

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
            'pitchX': pitchPos?['x'],
            'pitchY': pitchPos?['y'],
            'photo': photoUrl,
            'hasGoal': scorersIds.contains(pid),
          };

          final status = (pMap['status'] as num?)?.toInt() ?? 0;
          if (status == 1) {
            starters.add(item);
          } else if (status == 2) {
            bench.add(item);
          }
        }

        if (starters.isEmpty && lineupObj['starters'] is List) {
          for (final s in (lineupObj['starters'] as List)) {
            final sMap = _asMap(s);
            if (sMap != null) {
              final mapped = sMap.map((k, v) => MapEntry(k.toString(), v));
              if (!canShowRatings) mapped['rating'] = '';
              starters.add(mapped);
            }
          }
        }
        if (bench.isEmpty && lineupObj['bench'] is List) {
          for (final b in (lineupObj['bench'] as List)) {
            final bMap = _asMap(b);
            if (bMap != null) {
              final mapped = bMap.map((k, v) => MapEntry(k.toString(), v));
              if (!canShowRatings) mapped['rating'] = '';
              bench.add(mapped);
            }
          }
        }

        starters.sort((a, b) {
          final posA = (a['position'] as int?) ?? 9;
          final posB = (b['position'] as int?) ?? 9;
          if (posA != posB && posA > 0 && posB > 0) {
            return posA.compareTo(posB);
          }
          final yA = (a['pitchY'] as num?) ?? 0;
          final yB = (b['pitchY'] as num?) ?? 0;
          return yA.compareTo(yB);
        });

        final resolvedType = _resolveLineupType(
          statusUpper: effectiveStatusUpper,
          comp: comp,
          lineupObj: lineupObj,
          starters: starters,
        );

        return {
          'formation': formation,
          'starters': starters,
          'bench': bench,
          'coach': coach,
          'lineupType': resolvedType,
          'isConfirmed': resolvedType == 'confirmed',
          'labelAr': resolvedType == 'confirmed'
              ? 'التشكيلة الأساسية'
              : (resolvedType == 'predicted'
                  ? 'التشكيلة المتوقعة'
                  : 'التشكيلة غير متاحة'),
        };
      }

      var parsedHomeLineup = parseLineupData(homeComp);
      var parsedAwayLineup = parseLineupData(awayComp);

      if ((parsedHomeLineup['starters'] as List).isEmpty) {
        try {
          final lineupsUri =
              Uri.parse('${AppConfig.proxyBaseUrl}/365/lineups?id=$id');
          final lRes =
              await http.get(lineupsUri).timeout(const Duration(seconds: 8));
          if (lRes.statusCode == 200) {
            final lDecoded =
                jsonDecode(utf8.decode(lRes.bodyBytes, allowMalformed: true));
            final lMap = _asMap(lDecoded) ?? <dynamic, dynamic>{};
            final root = _asMap(lMap['data']) ?? lMap;
            final lineupsNode = _asMap(root['lineups']) ?? root;
            final lHome = _asMap(lineupsNode['home']) ??
                _asMap(lineupsNode['homeTeam']) ??
                _asMap(lMap['home']) ??
                <dynamic, dynamic>{};
            final lAway = _asMap(lineupsNode['away']) ??
                _asMap(lineupsNode['awayTeam']) ??
                _asMap(lMap['away']) ??
                <dynamic, dynamic>{};
            if (lHome.isNotEmpty) parsedHomeLineup = parseLineupData(lHome);
            if (lAway.isNotEmpty) parsedAwayLineup = parseLineupData(lAway);
          }
        } catch (_) {}
      }

      final newStartersEmpty = (parsedHomeLineup['starters'] as List).isEmpty;
      final newIsConfirmed = parsedHomeLineup['isConfirmed'] == true;

      JsonMap resolvedLineups;
      if (!newStartersEmpty && (newIsConfirmed || !existingHomeConfirmed)) {
        resolvedLineups = <String, dynamic>{
          'home': parsedHomeLineup,
          'away': parsedAwayLineup,
        };
      } else if (existingLineups != null) {
        resolvedLineups = existingLineups.map(
          (k, v) => MapEntry(k.toString(), v),
        );
      } else {
        resolvedLineups = <String, dynamic>{
          'home': parsedHomeLineup,
          'away': parsedAwayLineup,
        };
      }

      mMap['details'] = <String, dynamic>{
        'stadium': venue.isNotEmpty ? venue : (existingDetails['stadium'] ?? ''),
        'referee':
            referee.isNotEmpty ? referee : (existingDetails['referee'] ?? ''),
        'round':
            roundName.isNotEmpty ? roundName : (existingDetails['round'] ?? ''),
        'events': mappedEvents.isNotEmpty
            ? mappedEvents
            : (existingDetails['events'] ?? <dynamic>[]),
        'stats': mappedStats.isNotEmpty
            ? mappedStats
            : (existingDetails['stats'] ?? <dynamic>[]),
        'h2h': mappedH2h.isNotEmpty
            ? mappedH2h
            : (existingDetails['h2h'] ?? <dynamic>[]),
        'lineups': resolvedLineups,
      };
    } catch (_) {}
  }
}
