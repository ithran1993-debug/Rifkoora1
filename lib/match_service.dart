import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'match_details_screen.dart';
import 'match_model.dart';

class MatchService {
  MatchService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  Map<String, String> get _headers => const {
        'Accept': 'application/json',
        'X-App-Key': ApiConfig.appKey, // أو أبقِ القيمة مؤقتاً في ApiConfig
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
    debugPrint('========== RIFGOAL DEBUG ==========');
    debugPrint('REQUEST URL: $endpoint');

    final response = await _client
        .get(endpoint, headers: _headers)
        .timeout(ApiConfig.timeout);

    debugPrint('HTTP STATUS: ${response.statusCode}');

    if (response.statusCode != 200) {
      throw Exception('خطأ السيرفر: ${response.statusCode}');
    }

    final body = utf8.decode(response.bodyBytes);
    final decoded = jsonDecode(body);
    if (decoded is! Map) {
      throw Exception('صيغة بيانات السيرفر غير صحيحة.');
    }

    final Map<String, dynamic> json = Map<String, dynamic>.from(decoded);
    final List<dynamic>? data = _extractList(json, const [
      'response',
      'matches',
      'data',
      'items',
    ]);

    if (data == null) {
      throw Exception('لم يتم العثور على قائمة المباريات في استجابة السيرفر.');
    }

    final List<FootballMatch> matches = [];
    for (int i = 0; i < data.length; i++) {
      final item = data[i];
      if (item is! Map) continue;

      try {
        final matchJson = Map<String, dynamic>.from(item);
        final match = matchJson.containsKey('fixture')
            ? FootballMatch.fromApiSports(matchJson)
            : FootballMatch.fromWorkerJson(matchJson);
        matches.add(match);
      } catch (e) {
        debugPrint('MATCH PARSING ERROR AT INDEX $i: $e');
      }
    }

    debugPrint('SUCCESSFULLY PARSED: ${matches.length}');
    return matches;
  }

  Future<List<MatchEventItem>> fetchMatchEvents(int fixtureId) async {
    try {
      final json = await _getJsonMap('/fixtures/events', {'fixture': '$fixtureId'});
      final list = _extractList(json, const ['response', 'events', 'data']) ?? const [];

      return list.whereType().map((raw) {
        final m = Map<String, dynamic>.from(raw);
        final time = m['time'] is Map ? Map<String, dynamic>.from(m['time']) : const <String, dynamic>{};
        final team = m['team'] is Map ? Map<String, dynamic>.from(m['team']) : const <String, dynamic>{};
        final player = m['player'] is Map ? Map<String, dynamic>.from(m['player']) : const <String, dynamic>{};
        final assist = m['assist'] is Map ? Map<String, dynamic>.from(m['assist']) : const <String, dynamic>{};

        final typeRaw = (m['type'] ?? '').toString().toLowerCase();
        final detailRaw = (m['detail'] ?? '').toString();
        String mappedType = 'card_yellow';
        if (typeRaw.contains('goal')) {
          mappedType = 'goal';
        } else if (typeRaw.contains('subst')) {
          mappedType = 'sub';
        } else if (detailRaw.toLowerCase().contains('red')) {
          mappedType = 'card_red';
        }

        final elapsed = time['elapsed']?.toString() ?? m['minute']?.toString() ?? '';
        final extra = time['extra']?.toString();
        final minute = (extra != null && extra.isNotEmpty) ? '$elapsed+$extra' : elapsed;

        return MatchEventItem(
          minute: minute,
          type: mappedType,
          player: (player['name'] ?? m['player'] ?? 'لاعب').toString(),
          detail: assist['name']?.toString() ?? (detailRaw.isNotEmpty ? detailRaw : null),
          isHome: m['isHome'] == true || team['id'] == m['homeTeamId'],
        );
      }).toList();
    } catch (e) {
      debugPrint('FETCH EVENTS ERROR: $e');
      return const [];
    }
  }

  Future> fetchMatchLineups(int fixtureId) async {
    try {
      final json = await _getJsonMap('/fixtures/lineups', {'fixture': '$fixtureId'});
      final list = _extractList(json, const ['response', 'lineups', 'data']) ?? const [];
      if (list.isEmpty) return const {};

      final Map<String, MatchLineupData> result = {};
      for (int i = 0; i < list.length && i < 2; i++) {
        final raw = list[i];
        if (raw is! Map) continue;
        final m = Map<String, dynamic>.from(raw);
        final key = i == 0 ? 'home' : 'away';

        final startXI = (m['startXI'] as List? ?? const [])
            .map((p) => p is Map ? (p['player']?['name'] ?? p['name'] ?? '').toString() : p.toString())
            .where((s) => s.isNotEmpty)
            .toList();

        final subs = (m['substitutes'] as List? ?? const [])
            .map((p) => p is Map ? (p['player']?['name'] ?? p['name'] ?? '').toString() : p.toString())
            .where((s) => s.isNotEmpty)
            .toList();

        result[key] = MatchLineupData(
          formation: (m['formation'] ?? 'غير محددة').toString(),
          startXI: startXI,
          substitutes: subs,
        );
      }
      return result;
    } catch (e) {
      debugPrint('FETCH LINEUPS ERROR: $e');
      return const {};
    }
  }

  Future<List<MatchStatItem>> fetchMatchStatistics(int fixtureId) async {
    try {
      final json = await _getJsonMap('/fixtures/statistics', {'fixture': '$fixtureId'});
      final list = _extractList(json, const ['response', 'statistics', 'data']) ?? const [];
      if (list.length < 2) return const [];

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
    } catch (e) {
      debugPrint('FETCH STATS ERROR: $e');
      return const [];
    }
  }

  Future<List<HeadToHeadItem>> fetchHeadToHead(int homeTeamId, int awayTeamId) async {
    try {
      final json = await _getJsonMap('/fixtures/headtohead', {
        'h2h': '$homeTeamId-$awayTeamId',
      });
      final list = _extractList(json, const ['response', 'h2h', 'data']) ?? const [];

      return list.whereType().map((raw) {
        final m = Map<String, dynamic>.from(raw);
        final fixture = m['fixture'] is Map ? Map<String, dynamic>.from(m['fixture']) : const <String, dynamic>{};
        final league = m['league'] is Map ? Map<String, dynamic>.from(m['league']) : const <String, dynamic>{};
        final teams = m['teams'] is Map ? Map<String, dynamic>.from(m['teams']) : const <String, dynamic>{};
        final goals = m['goals'] is Map ? Map<String, dynamic>.from(m['goals']) : const <String, dynamic>{};

        final date = (fixture['date'] ?? '').toString().split('T').first;
        final home = (teams['home']?['name'] ?? '').toString();
        final away = (teams['away']?['name'] ?? '').toString();
        final score = '${goals['home'] ?? '-'} - ${goals['away'] ?? '-'}';

        return HeadToHeadItem(
          date: date,
          league: (league['name'] ?? '').toString(),
          homeTeam: home,
          awayTeam: away,
          score: score,
        );
      }).toList();
    } catch (e) {
      debugPrint('FETCH H2H ERROR: $e');
      return const [];
    }
  }

  Future> _getJsonMap(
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
