import 'dart:convert';
import 'package:http/http.dart' as http;
import 'app_config.dart';

class ApiService {
  static List _cachedAllMatches = [];

  static DateTime? parseMatchStart(dynamic m) {
    final ts = m['timestamp']?.toString() ?? '';
    if (ts.isNotEmpty) {
      final hasZone = ts.endsWith('Z') || ts.contains('+');
      final p = DateTime.tryParse(hasZone ? ts : '${ts}Z');
      if (p != null) return p.toUtc();
    }
    final d = m['date']?.toString() ?? '';
    final t = m['time']?.toString() ?? '';
    if (d.isNotEmpty && t.contains(':')) {
      final localParsed = DateTime.tryParse('$d $t:00');
      if (localParsed != null) return localParsed.toUtc();
    }
    return null;
  }

  static bool isMatchLive(dynamic m) {
    final st = (m['status'] ?? '').toString().toUpperCase();
    if (['LIVE', '1H', '2H', 'HT', 'ET', 'PEN'].contains(st)) return true;
    if (st == 'NS') {
      final start = parseMatchStart(m);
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
    final rawMin = (m['minute'] ?? '').toString().trim();
    if (rawMin.isNotEmpty) return rawMin;
    final start = parseMatchStart(m);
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
    final parsed = parseMatchStart(match);
    if (parsed != null) return toLocalIsoDate(parsed);
    final rawDate = match['date']?.toString() ?? fallbackDate;
    return rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
  }

  static String getLocalMatchTime(dynamic match) {
    final parsed = parseMatchStart(match)?.toLocal();
    if (parsed != null) {
      final h = parsed.hour.toString().padLeft(2, '0');
      final m = parsed.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }
    return match['time']?.toString() ?? '20:00';
  }

  static String resolveNewsImage(dynamic item) {
    String raw = (item['image'] ??
            item['img'] ??
            item['imageUrl'] ??
            item['photo'] ??
            '')
        .toString()
        .trim();
    if (raw.isEmpty) return '';
    if (raw.startsWith('//')) return 'https:$raw';
    if (raw.startsWith('/')) return '${AppConfig.baseUrl}${raw.substring(1)}';
    if (!raw.startsWith('http')) return '${AppConfig.baseUrl}$raw';
    return raw;
  }

  static Future fetchAppData() async {
    final uri = Uri.parse(
        '${AppConfig.dataUrl}?t=${DateTime.now().millisecondsSinceEpoch}');
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }
    final data = Map.from(jsonDecode(utf8.decode(response.bodyBytes)) as Map);
    if (data['matches'] is List) {
      _cachedAllMatches = data['matches'] as List;
    }
    return data;
  }

  static Future pollLiveMatchesFrom365(
      List matches, String todayIso) async {
    _cachedAllMatches = matches;
    final hasToday = matches.any(
      (m) => m is Map && getLocalMatchDate(m, todayIso) == todayIso,
    );
    if (!hasToday) return false;

    try {
      final parts = todayIso.split('-');
      final dateParam = '${parts[2]}/${parts[1]}/${parts[0]}';
      final uri =
          Uri.parse('${AppConfig.proxyBaseUrl}/365/today?date=$dateParam');
      final res = await http.get(uri).timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return false;
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      final games = json['games'] is List ? json['games'] as List : [];
      if (games.isEmpty) return false;

      final Map gameMap = {
        for (final g in games)
          if (g is Map && g['id'] != null) g['id'].toString(): g
      };

      bool changed = false;
      for (final m in matches) {
        if (m is! Map) continue;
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
      return changed;
    } catch (_) {
      return false;
    }
  }

  static List _extractStatsList(dynamic rawStats) {
    if (rawStats is! List) return [];
    final List out = [];
    for (final s in rawStats) {
      if (s is! Map) continue;
      if (s['statistics'] is List) {
        for (final sub in (s['statistics'] as List)) {
          if (sub is Map) {
            out.add({
              'title': sub['name'] ?? sub['title'] ?? '',
              'home': sub['homeValue'] ?? sub['home'] ?? '0',
              'away': sub['awayValue'] ?? sub['away'] ?? '0',
            });
          }
        }
      } else {
        out.add({
          'title': s['name'] ?? s['title'] ?? '',
          'home': s['homeValue'] ?? s['home'] ?? '0',
          'away': s['awayValue'] ?? s['away'] ?? '0',
        });
      }
    }
    return out;
  }

  static List _extractH2hList(dynamic json, dynamic g, dynamic currentMatch) {
    List rawH2h = [];
    if (json is Map && json['h2h'] is Map && json['h2h']['games'] is List) {
      rawH2h = json['h2h']['games'] as List;
    } else if (json is Map && json['games'] is List) {
      rawH2h = json['games'] as List;
    } else if (g is Map && g['h2hGames'] is List) {
      rawH2h = g['h2hGames'] as List;
    } else if (g is Map &&
        g['headToHead'] is Map &&
        g['headToHead']['games'] is List) {
      rawH2h = g['headToHead']['games'] as List;
    }

    if (rawH2h.isNotEmpty) {
      return rawH2h.take(8).map((hg) {
        final hc = hg['homeCompetitor'] ?? {};
        final ac = hg['awayCompetitor'] ?? {};
        return {
          'home': hc['name'] ?? '',
          'away': ac['name'] ?? '',
          'scoreHome': hc['score'] ?? 0,
          'scoreAway': ac['score'] ?? 0,
          'date': (hg['startTime'] ?? '').toString().split('T').first,
        };
      }).toList();
    }

    final hName = (currentMatch['home'] ?? '').toString().trim();
    final aName = (currentMatch['away'] ?? '').toString().trim();
    if (hName.isNotEmpty && aName.isNotEmpty && _cachedAllMatches.isNotEmpty) {
      final past = _cachedAllMatches.where((item) {
        if (item is! Map) return false;
        if (item['id'] == currentMatch['id']) return false;
        final st = (item['status'] ?? '').toString().toUpperCase();
        if (st != 'FT') return false;
        final ih = (item['home'] ?? '').toString().trim();
        final ia = (item['away'] ?? '').toString().trim();
        return (ih == hName && ia == aName) || (ih == aName && ia == hName);
      }).toList();

      return past.take(6).map((pm) {
        return {
          'home': pm['home'] ?? '',
          'away': pm['away'] ?? '',
          'scoreHome': pm['scoreHome'] ?? 0,
          'scoreAway': pm['scoreAway'] ?? 0,
          'date': pm['date'] ?? '',
        };
      }).toList();
    }

    return [];
  }

  static Future fetchSingleMatchDetails(dynamic m) async {
    final id = m['id']?.toString();
    if (id == null || id.isEmpty) return;

    final existingDetails = m['details'] is Map ? m['details'] as Map : {};
    final hasManualEvents = existingDetails['events'] is List &&
        (existingDetails['events'] as List).isNotEmpty;
    final hasManualStats = existingDetails['stats'] is List &&
        (existingDetails['stats'] as List).isNotEmpty;
    final hasManualH2h = existingDetails['h2h'] is List &&
        (existingDetails['h2h'] as List).isNotEmpty;
    final hasManualLineups = existingDetails['lineups'] is Map &&
        ((existingDetails['lineups']['home']?['starters'] as List?)
                ?.isNotEmpty ==
            true);

    if ((hasManualEvents || hasManualStats || hasManualLineups) &&
        (m['status'] ?? 'NS').toString().toUpperCase() != 'LIVE') {
      return;
    }

    try {
      final uri = Uri.parse('${AppConfig.proxyBaseUrl}/365/match?id=$id');
      final res = await http.get(uri).timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return;
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      final g = (json is Map && json['game'] is Map) ? json['game'] : json;
      if (g is! Map) return;

      final homeComp = g['homeCompetitor'] is Map ? g['homeCompetitor'] : {};
      final awayComp = g['awayCompetitor'] is Map ? g['awayCompetitor'] : {};
      final homeId = homeComp['id'];
      final statusGroup = g['statusGroup'];

      if (statusGroup == 3 || statusGroup == 4) {
        m['status'] = statusGroup == 3 ? 'LIVE' : 'FT';
        m['scoreHome'] =
            (homeComp['score'] as num?)?.toInt() ?? m['scoreHome'] ?? 0;
        m['scoreAway'] =
            (awayComp['score'] as num?)?.toInt() ?? m['scoreAway'] ?? 0;
        if (statusGroup == 3) {
          m['minute'] = g['gameTimeDisplay']?.toString() ?? m['minute'];
        }
      }

      final venue =
          g['venue'] is Map ? (g['venue']['name']?.toString() ?? '') : '';
      if (venue.isNotEmpty) m['stadium'] = venue;

      final referee =
          g['officials'] is List && (g['officials'] as List).isNotEmpty
              ? ((g['officials'] as List).first['name']?.toString() ?? '')
              : '';
      final roundName = g['roundName']?.toString() ?? '';

      final membersList = g['members'] is List ? g['members'] as List : [];
      final Map membersMap = {};
      for (final mem in membersList) {
        if (mem is Map && mem['id'] != null) {
          membersMap[mem['id']] = Map.from(mem);
        }
      }

      final rawEvents = g['events'] is List ? g['events'] as List : [];
      final Set scorersIds = {};
      final mappedEvents = rawEvents.map((e) {
        final typeName = (e['eventType']?['name'] ?? '').toString();
        final typeId = (e['eventType']?['id'] as num?)?.toInt() ?? 0;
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
        final pId = e['playerId'];
        final pName = membersMap[pId]?['name']?.toString() ??
            (e['playerName']?.toString() ?? '');
        if (!isCard && !isSub && pId != null) {
          scorersIds.add(pId);
        }
        return {
          'time': e['gameTimeDisplay'] ?? "${e['gameTime'] ?? ''}'",
          'type': isSub
              ? 'sub'
              : (isCard ? (isRed ? 'red_card' : 'yellow_card') : 'goal'),
          'player': pName,
          'playerId': pId,
          'isHome': e['competitorId'] == homeId,
        };
      }).toList();

      List mappedStats = _extractStatsList(
          g['statistics'] ?? (json is Map ? json['statistics'] : null));
      List mappedH2h = _extractH2hList(json, g, m);

      if (mappedStats.isEmpty) {
        try {
          final statsUri =
              Uri.parse('${AppConfig.proxyBaseUrl}/365/stats?id=$id');
          final sRes =
              await http.get(statsUri).timeout(const Duration(seconds: 8));
          if (sRes.statusCode == 200) {
            final sJson = jsonDecode(utf8.decode(sRes.bodyBytes));
            mappedStats = _extractStatsList(sJson['statistics'] ??
                (sJson['games'] is List && (sJson['games'] as List).isNotEmpty
                    ? (sJson['games'] as List).first['statistics']
                    : null));
          }
        } catch (_) {}
      }

      if (mappedH2h.isEmpty) {
        try {
          final h2hUri = Uri.parse('${AppConfig.proxyBaseUrl}/365/h2h?id=$id');
          final hRes =
              await http.get(h2hUri).timeout(const Duration(seconds: 8));
          if (hRes.statusCode == 200) {
            final hJson = jsonDecode(utf8.decode(hRes.bodyBytes));
            mappedH2h = _extractH2hList(hJson, null, m);
          }
        } catch (_) {}
      }

      Map parseLineupData(dynamic comp) {
        final lineupObj =
            comp is Map && comp['lineups'] is Map ? comp['lineups'] as Map : {};
        final formation = lineupObj['formation']?.toString() ?? '';
        final members =
            lineupObj['members'] is List ? lineupObj['members'] as List : [];

        final List starters = [];
        final List bench = [];
        Map? coach;

        final rawCoach = lineupObj['coach'] ??
            (comp is Map ? comp['coach'] : null) ??
            (lineupObj['manager']);
        if (rawCoach is Map) {
          final cid = rawCoach['id'];
          final cInfo = membersMap[cid] ?? {};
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

        for (final p in members) {
          if (p is! Map) continue;
          final pid = p['id'];
          final info = membersMap[pid] ?? {};
          final pName =
              info['name']?.toString() ?? (p['name']?.toString() ?? '');
          final jersey = p['jerseyNumber']?.toString() ??
              (info['jerseyNumber']?.toString() ?? '');
          final rating =
              p['ranking']?.toString() ?? p['rating']?.toString() ?? '';

          int pos = 0;
          if (p['position'] is Map) {
            pos = (p['position']['id'] as num?)?.toInt() ?? 0;
          } else if (p['position'] is num) {
            pos = (p['position'] as num).toInt();
          } else if (info['position'] is Map) {
            pos = (info['position']['id'] as num?)?.toInt() ?? 0;
          } else if (info['position'] is num) {
            pos = (info['position'] as num).toInt();
          }

          final pitchPos =
              p['pitchPosition'] is Map ? p['pitchPosition'] : null;

          final athleteId = info['athleteId'] ?? p['athleteId'] ?? pid;
          final directImg =
              (info['image'] ?? p['image'] ?? info['photo'] ?? p['photo'] ?? '')
                  .toString()
                  .trim();
          final photoUrl = directImg.isNotEmpty
              ? directImg
              : (athleteId != null
                  ? 'https://imagecache.365scores.com/image/upload/f_png,w_120,h_120,c_limit,q_auto:eco,dpr_2,d_Athletes:default.png,r_max,c_thumb,g_face,z_0.65/Athletes/$athleteId'
                  : '');

          final Map item = {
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

          final status = (p['status'] as num?)?.toInt() ?? 0;
          if (status == 1) {
            starters.add(item);
          } else if (status == 2) {
            bench.add(item);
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

        return {
          'formation': formation,
          'starters': starters,
          'bench': bench,
          'coach': coach,
        };
      }

      final parsedHomeLineup = parseLineupData(homeComp);
      final parsedAwayLineup = parseLineupData(awayComp);

      m['details'] = {
        'stadium': venue.isNotEmpty ? venue : (existingDetails['stadium'] ?? ''),
        'referee':
            referee.isNotEmpty ? referee : (existingDetails['referee'] ?? ''),
        'round':
            roundName.isNotEmpty ? roundName : (existingDetails['round'] ?? ''),
        'events': mappedEvents.isNotEmpty
            ? mappedEvents
            : (existingDetails['events'] ?? []),
        'stats': mappedStats.isNotEmpty
            ? mappedStats
            : (existingDetails['stats'] ?? []),
        'h2h':
            mappedH2h.isNotEmpty ? mappedH2h : (existingDetails['h2h'] ?? []),
        'lineups': (parsedHomeLineup['starters'] as List).isNotEmpty
            ? {
                'home': parsedHomeLineup,
                'away': parsedAwayLineup,
              }
            : (existingDetails['lineups'] ??
                {
                  'home': parsedHomeLineup,
                  'away': parsedAwayLineup,
                }),
      };
    } catch (_) {}
  }
}
