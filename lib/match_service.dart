import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'match_details_screen.dart';
import 'match_model.dart';

class MatchBundleData {
  const MatchBundleData({
    required this.lineups,
    required this.events,
    required this.statistics,
    required this.headToHead,
  });

  final Map<String, MatchLineupData> lineups;
  final List<MatchEventItem> events;
  final List<MatchStatItem> statistics;
  final List<HeadToHeadItem> headToHead;
}

class MatchService {
  MatchService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Map<String, String> get _headers => const {
        'Accept': 'application/json',
        'X-App-Key': ApiConfig.appKey,
      };

  Future<List<FootballMatch>> fetchMatches({
    required Uri endpoint,
  }) async {
    try {
      return await _fetchFromUrl(endpoint);
    } catch (primaryError) {
      debugPrint('PRIMARY WORKER FAILED, TRYING FALLBACK: $primaryError');
      final baseFallback = Uri.parse(ApiConfig.fallbackEndpoint);
      final mergedQuery = <String, String>{
        ...baseFallback.queryParameters,
        ...endpoint.queryParameters,
        't': DateTime.now().millisecondsSinceEpoch.toString(),
      };
      final fallbackUri = baseFallback.replace(queryParameters: mergedQuery);
      return await _fetchFromUrl(fallbackUri);
    }
  }

  Future<List<FootballMatch>> _fetchFromUrl(Uri endpoint) async {
    final response = await _client
        .get(endpoint, headers: _headers)
        .timeout(ApiConfig.timeout);

    if (response.statusCode != 200) {
      throw Exception('خطأ السيرفر: ${response.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) {
      throw Exception('صيغة بيانات السيرفر غير صحيحة.');
    }

    final json = Map<String, dynamic>.from(decoded);
    final data =
        _extractList(json, const ['response', 'matches', 'data', 'items']);
    if (data == null) {
      throw Exception('لم يتم العثور على قائمة المباريات في استجابة السيرفر.');
    }

    final matches = <FootballMatch>[];
    for (var i = 0; i < data.length; i++) {
      final item = data[i];
      if (item is! Map) continue;
      try {
        final matchJson = Map<String, dynamic>.from(item);
        matches.add(
          matchJson.containsKey('fixture')
              ? FootballMatch.fromApiSports(matchJson)
              : FootballMatch.fromWorkerJson(matchJson),
        );
      } catch (e) {
        debugPrint('MATCH PARSING ERROR AT INDEX $i: $e');
      }
    }
    return matches;
  }

  Future<MatchBundleData> fetchMatchDetailsBundle({
    required int fixtureId,
    int? homeTeamId,
    int? awayTeamId,
  }) async {
    final query = <String, String>{'fixture': '$fixtureId'};
    if (homeTeamId != null && awayTeamId != null) {
      query['h2h'] = '$homeTeamId-$awayTeamId';
    }

    final json = await _getJsonMap('/fixtures/details', query);

    final lineups = _parseLineups(json['lineups']);
    final events = _parseEvents(json['events']);
    final statistics = _parseStatistics(json['statistics']);
    final h2h = _parseHeadToHead(json['headtohead']);

    return MatchBundleData(
      lineups: lineups,
      events: events,
      statistics: statistics,
      headToHead: h2h,
    );
  }

  Future<List<MatchEventItem>> fetchMatchEvents(int fixtureId) async {
    try {
      final json =
          await _getJsonMap('/fixtures/events', {'fixture': '$fixtureId'});
      final raw = json['events'] ?? json['response'] ?? json['data'];
      return _parseEvents(raw);
    } catch (e) {
      debugPrint('FETCH EVENTS ERROR: $e');
      return const [];
    }
  }

  Future<Map<String, MatchLineupData>> fetchMatchLineups(int fixtureId) async {
    try {
      final json =
          await _getJsonMap('/fixtures/lineups', {'fixture': '$fixtureId'});
      final raw = json['lineups'] ?? json['response'] ?? json['data'];
      return _parseLineups(raw);
    } catch (e) {
      debugPrint('FETCH LINEUPS ERROR: $e');
      return const {};
    }
  }

  Future<List<MatchStatItem>> fetchMatchStatistics(int fixtureId) async {
    try {
      final json =
          await _getJsonMap('/fixtures/statistics', {'fixture': '$fixtureId'});
      final raw = json['statistics'] ?? json['response'] ?? json['data'];
      return _parseStatistics(raw);
    } catch (e) {
      debugPrint('FETCH STATS ERROR: $e');
      return const [];
    }
  }

  Future<List<HeadToHeadItem>> fetchHeadToHead(
    int homeTeamId,
    int awayTeamId,
  ) async {
    try {
      final json = await _getJsonMap('/fixtures/headtohead', {
        'h2h': '$homeTeamId-$awayTeamId',
      });
      final raw =
          json['headtohead'] ?? json['response'] ?? json['h2h'] ?? json['data'];
      return _parseHeadToHead(raw);
    } catch (e) {
      debugPrint('FETCH H2H ERROR: $e');
      return const [];
    }
  }

  Map<String, MatchLineupData> _parseLineups(dynamic rawLineups) {
    final Map<String, MatchLineupData> result = {};

    void parseSide(String key, dynamic sideRaw) {
      if (sideRaw is! Map) return;
      final m = Map<String, dynamic>.from(sideRaw);

      List<String> mapPlayers(dynamic listRaw) {
        if (listRaw is! List) return const [];
        return listRaw.map((entry) {
          if (entry is! Map) return entry.toString();
          final entryMap = Map<String, dynamic>.from(entry);
          final playerMap = entryMap['player'] is Map
              ? Map<String, dynamic>.from(entryMap['player'])
              : entryMap;

          final id = (playerMap['id'] ?? '').toString().trim();
          final name = (playerMap['name'] ?? '').toString().trim();
          final pos = (playerMap['pos'] ?? playerMap['position'] ?? '')
              .toString()
              .trim();
          final number = (playerMap['number'] ?? '').toString().trim();

          if (name.isNotEmpty) {
            return number.isNotEmpty ? '#$number $name' : name;
          }
          if (id.isNotEmpty) {
            return pos.isNotEmpty ? 'لاعب #$id ($pos)' : 'لاعب #$id';
          }
          return '';
        }).where((s) => s.isNotEmpty).toList();
      }

      // API-Football: وجود startXI يعني غالباً رسمية بعد الإعلان
      final startXI = mapPlayers(m['startXI']);
      final subs = mapPlayers(m['substitutes']);
      result[key] = MatchLineupData(
        formation: (m['formation'] ?? 'غير محددة').toString(),
        startXI: startXI,
        substitutes: subs,
        isConfirmed: startXI.isNotEmpty,
      );
    }

    if (rawLineups is Map) {
      final map = Map<String, dynamic>.from(rawLineups);
      if (map.containsKey('home') || map.containsKey('away')) {
        parseSide('home', map['home']);
        parseSide('away', map['away']);
        return result;
      }
    }

    final list = rawLineups is List
        ? rawLineups
        : (rawLineups is Map
            ? _extractList(Map<String, dynamic>.from(rawLineups),
                const ['response', 'lineups', 'data'])
            : null);

    if (list == null || list.isEmpty) return const {};
    for (var i = 0; i < list.length && i < 2; i++) {
      parseSide(i == 0 ? 'home' : 'away', list[i]);
    }
    return result;
  }

  List<MatchEventItem> _parseEvents(dynamic rawEvents) {
    final list = rawEvents is List
        ? rawEvents
        : (rawEvents is Map
            ? _extractList(Map<String, dynamic>.from(rawEvents),
                const ['response', 'events', 'data'])
            : null);
    if (list == null) return const [];

    return list.whereType().map((raw) {
      final m = Map<String, dynamic>.from(raw);
      final time = m['time'] is Map
          ? Map<String, dynamic>.from(m['time'])
          : const <String, dynamic>{};
      final team = m['team'] is Map
          ? Map<String, dynamic>.from(m['team'])
          : const <String, dynamic>{};
      final player = m['player'] is Map
          ? Map<String, dynamic>.from(m['player'])
          : const <String, dynamic>{};
      final assist = m['assist'] is Map
          ? Map<String, dynamic>.from(m['assist'])
          : const <String, dynamic>{};

      final typeRaw = (m['type'] ?? '').toString().toLowerCase();
      final detailRaw = (m['detail'] ?? '').toString();
      var mappedType = 'card_yellow';
      if (typeRaw.contains('goal')) {
        mappedType = 'goal';
      } else if (typeRaw.contains('subst')) {
        mappedType = 'sub';
      } else if (detailRaw.toLowerCase().contains('red')) {
        mappedType = 'card_red';
      }

      final elapsed =
          time['elapsed']?.toString() ?? m['minute']?.toString() ?? '';
      final extra = time['extra']?.toString();
      final minute =
          (extra != null && extra.isNotEmpty) ? '$elapsed+$extra' : elapsed;

      final playerName =
          (player['name'] ?? m['playerName'] ?? '').toString().trim();
      final playerId = (player['id'] ?? '').toString().trim();

      return MatchEventItem(
        minute: minute,
        type: mappedType,
        player: playerName.isNotEmpty
            ? playerName
            : (playerId.isNotEmpty ? 'لاعب #$playerId' : 'لاعب'),
        detail: assist['name']?.toString() ??
            (detailRaw.isNotEmpty ? detailRaw : null),
        isHome: m['isHome'] == true ||
            (team['id'] != null && team['id'] == m['homeTeamId']),
      );
    }).toList();
  }

  List<MatchStatItem> _parseStatistics(dynamic rawStats) {
    final list = rawStats is List
        ? rawStats
        : (rawStats is Map
            ? _extractList(Map<String, dynamic>.from(rawStats),
                const ['response', 'statistics', 'data'])
            : null);
    if (list == null || list.length < 2) return const [];

    final homeStats = _statsMap(list[0]);
    final awayStats = _statsMap(list[1]);
    final keys = <String>{...homeStats.keys, ...awayStats.keys};

    return keys.map((label) {
      final hRaw = homeStats[label] ?? '0';
      final aRaw = awayStats[label] ?? '0';
      final hNum = double.tryParse(hRaw.replaceAll('%', '')) ?? 0;
      final aNum = double.tryParse(aRaw.replaceAll('%', '')) ?? 0;
      final total = hNum + aNum;
      final ratio = total > 0 ? (hNum / total) : 0.5;

      return MatchStatItem(
        label: label,
        homeValue: hRaw,
        awayValue: aRaw,
        homeRatio: ratio,
      );
    }).toList();
  }

  List<HeadToHeadItem> _parseHeadToHead(dynamic rawH2H) {
    final list = rawH2H is List
        ? rawH2H
        : (rawH2H is Map
            ? _extractList(Map<String, dynamic>.from(rawH2H),
                const ['response', 'h2h', 'data'])
            : null);
    if (list == null) return const [];

    return list.whereType().map((raw) {
      final m = Map<String, dynamic>.from(raw);
      final fixture = m['fixture'] is Map
          ? Map<String, dynamic>.from(m['fixture'])
          : const <String, dynamic>{};
      final league = m['league'] is Map
          ? Map<String, dynamic>.from(m['league'])
          : const <String, dynamic>{};
      final teams = m['teams'] is Map
          ? Map<String, dynamic>.from(m['teams'])
          : const <String, dynamic>{};
      final goals = m['goals'] is Map
          ? Map<String, dynamic>.from(m['goals'])
          : const <String, dynamic>{};

      final date =
          (fixture['date'] ?? m['date'] ?? '').toString().split('T').first;
      final home =
          (teams['home']?['name'] ?? m['homeTeam'] ?? '').toString();
      final away =
          (teams['away']?['name'] ?? m['awayTeam'] ?? '').toString();
      final score = m['score']?.toString() ??
          '${goals['home'] ?? '-'} - ${goals['away'] ?? '-'}';

      return HeadToHeadItem(
        date: date,
        league: (league['name'] ?? m['league'] ?? '').toString(),
        homeTeam: home,
        awayTeam: away,
        score: score,
      );
    }).toList();
  }

  Future<Map<String, dynamic>> _getJsonMap(
    String path,
    Map<String, String> query,
  ) async {
    final base = Uri.parse(ApiConfig.secureApiUrl);
    final uri = base.replace(
      path: '${base.path.replaceAll(RegExp(r'/+$'), '')}$path',
      queryParameters: query,
    );

    final response = await _client
        .get(uri, headers: _headers)
        .timeout(ApiConfig.timeout);

    if (response.statusCode != 200) {
      throw Exception('خطأ السيرفر: ${response.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) {
      throw Exception('صيغة JSON غير صحيحة');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Map<String, String> _statsMap(dynamic rawTeamStats) {
    if (rawTeamStats is! Map) return const {};
    final stats = rawTeamStats['statistics'];
    if (stats is! List) return const {};
    final map = <String, String>{};
    for (final item in stats) {
      if (item is Map) {
        final type = item['type']?.toString();
        if (type != null && type.isNotEmpty) {
          map[type] = (item['value'] ?? '0').toString();
        }
      }
    }
    return map;
  }

  List<dynamic>? _extractList(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      if (json[key] is List) {
        return json[key] as List<dynamic>;
      }
    }
    return null;
  }

  void dispose() {
    _client.close();
  }
}
