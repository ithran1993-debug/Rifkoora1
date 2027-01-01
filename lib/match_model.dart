/// نموذج مباراة — مصدر واحد: Cloudflare Worker (لوحة RifKoora)
/// تم حذف fromApiSports / API-Football بالكامل.
class FootballMatch {
  final int id;
  final int leagueId;

  final int? homeTeamId;
  final int? awayTeamId;

  final String leagueName;
  final String leagueCountry;

  final String homeTeam;
  final String awayTeam;

  final String homeLogo;
  final String awayLogo;

  final int? homeScore;
  final int? awayScore;

  final DateTime date;

  final String status;
  final String statusLong;

  final int? elapsed;

  final String stadium;
  final String referee;
  final String channel;
  final String commentator;

  FootballMatch({
    required this.id,
    this.leagueId = 0,
    this.homeTeamId,
    this.awayTeamId,
    required this.leagueName,
    required this.leagueCountry,
    required this.homeTeam,
    required this.awayTeam,
    required this.homeLogo,
    required this.awayLogo,
    this.homeScore,
    this.awayScore,
    required this.date,
    required this.status,
    required this.statusLong,
    this.elapsed,
    required this.stadium,
    required this.referee,
    this.channel = '',
    this.commentator = '',
  });

  /// قراءة بيانات اللوحة / app_data.json من الـ Worker
  factory FootballMatch.fromWorkerJson(Map<String, dynamic> json) {
    final leagueStr = _toString(json['league'] ?? json['leagueName']).trim();

    final minuteStr = _toString(json['minute']).trim();
    final parsedElapsed = int.tryParse(
      minuteStr.replaceAll(RegExp(r'[^0-9]'), ''),
    );

    final homeMap = json['home'] is Map
        ? Map<String, dynamic>.from(json['home'] as Map)
        : const <String, dynamic>{};
    final awayMap = json['away'] is Map
        ? Map<String, dynamic>.from(json['away'] as Map)
        : const <String, dynamic>{};
    final scoreMap = json['score'] is Map
        ? Map<String, dynamic>.from(json['score'] as Map)
        : const <String, dynamic>{};
    final fullTimeMap = scoreMap['fullTime'] is Map
        ? Map<String, dynamic>.from(scoreMap['fullTime'] as Map)
        : const <String, dynamic>{};
    final detailsMap = json['details'] is Map
        ? Map<String, dynamic>.from(json['details'] as Map)
        : const <String, dynamic>{};

    final homeId = _nullableInt(
      json['homeTeamId'] ?? json['homeId'] ?? homeMap['id'],
    );
    final awayId = _nullableInt(
      json['awayTeamId'] ?? json['awayId'] ?? awayMap['id'],
    );

    final homeName = homeMap.isNotEmpty
        ? _toString(homeMap['name'])
        : _toString(json['home'] ?? json['homeTeam']);
    final awayName = awayMap.isNotEmpty
        ? _toString(awayMap['name'])
        : _toString(json['away'] ?? json['awayTeam']);

    int? homeScore = _nullableInt(
      json['scoreHome'] ??
          json['homeScore'] ??
          json['goalsHome'] ??
          json['home_goals'] ??
          scoreMap['home'] ??
          fullTimeMap['home'] ??
          homeMap['score'] ??
          homeMap['goals'] ??
          detailsMap['scoreHome'] ??
          detailsMap['homeScore'],
    );
    int? awayScore = _nullableInt(
      json['scoreAway'] ??
          json['awayScore'] ??
          json['goalsAway'] ??
          json['away_goals'] ??
          scoreMap['away'] ??
          fullTimeMap['away'] ??
          awayMap['score'] ??
          awayMap['goals'] ??
          detailsMap['scoreAway'] ??
          detailsMap['awayScore'],
    );

    // نص نتيجة مثل "2-1"
    if (homeScore == null || awayScore == null) {
      final rawScore = _toString(
        json['scoreText'] ??
            json['resultText'] ??
            json['ftScore'] ??
            json['result'] ??
            json['score'],
      ).trim();
      final m = RegExp(r'(\d+)\s*[-:]\s*(\d+)').firstMatch(rawScore);
      if (m != null) {
        homeScore ??= int.tryParse(m.group(1)!);
        awayScore ??= int.tryParse(m.group(2)!);
      }
    }

    final rawStatus = _toString(
      json['status'] ?? json['statusShort'] ?? json['state'],
    ).trim();

    final parsedDate = _parseDate(json);
    final normalizedStatus = _normalizeStatus(
      rawStatus,
      date: parsedDate,
      homeScore: homeScore,
      awayScore: awayScore,
    );

    return FootballMatch(
      id: _toInt(json['id'] ?? json['fixtureId']),
      leagueId: _nullableInt(json['competitionId'] ?? json['leagueId']) ??
          _mapLeagueId(leagueStr),
      homeTeamId: homeId,
      awayTeamId: awayId,
      leagueName: leagueStr,
      leagueCountry: _toString(json['country'] ?? json['leagueCountry']).trim(),
      homeTeam: homeName.trim(),
      awayTeam: awayName.trim(),
      homeLogo: _toString(json['homeLogo'] ?? homeMap['logo']).trim(),
      awayLogo: _toString(json['awayLogo'] ?? awayMap['logo']).trim(),
      homeScore: homeScore,
      awayScore: awayScore,
      date: parsedDate,
      status: normalizedStatus,
      statusLong: _toString(json['statusLong'] ?? json['statusText']).trim(),
      elapsed: parsedElapsed ?? _nullableInt(json['elapsed']),
      stadium: _toString(
        json['stadium'] ?? json['venue'] ?? detailsMap['stadium'],
      ).trim(),
      referee: _toString(
        json['referee'] ?? detailsMap['referee'],
      ).trim(),
      channel: _toString(json['channel']).trim(),
      commentator: _toString(json['commentator']).trim(),
    );
  }

  /// دمج timestamp أو date + time من الـ Worker
  static DateTime _parseDate(Map<String, dynamic> json) {
    final ts = _toString(json['timestamp']).trim();
    if (ts.isNotEmpty) {
      final hasZone = ts.endsWith('Z') ||
          ts.contains('+') ||
          RegExp(r'-\d{2}:?\d{2}$').hasMatch(ts);
      final p = DateTime.tryParse(hasZone ? ts : '${ts}Z');
      if (p != null) return p.toLocal();
    }

    final d = _toString(json['date']).trim();
    final t = _toString(json['time']).trim();
    if (d.isNotEmpty && t.contains(':')) {
      final normalized = t.length == 5 ? '$t:00' : t;
      final p = DateTime.tryParse('$d $normalized');
      if (p != null) return p;
    }
    if (d.isNotEmpty) {
      return DateTime.tryParse(d) ?? DateTime.now();
    }
    return DateTime.now();
  }

  static String _normalizeStatus(
    String raw, {
    DateTime? date,
    int? homeScore,
    int? awayScore,
  }) {
    final s = raw.trim().toUpperCase();

    const finishedSet = {
      'FT',
      'AET',
      'PEN',
      'ENDED',
      'FINISHED',
      'FINAL',
      'FULL_TIME',
      'FULLTIME',
      'COMPLETE',
      'COMPLETED',
      'CLOSED',
      'AWARDED',
      'انتهت',
      'انتهى',
    };
    if (finishedSet.contains(s)) return 'FT';

    const postponedSet = {
      'PST',
      'POSTP',
      'POSTPONED',
      'CANC',
      'CANCELLED',
      'ABD',
      'ABANDONED',
      'SUSP',
      'SUSPENDED',
      'مؤجلة',
      'ألغيت',
      'متوقفة',
    };
    if (postponedSet.contains(s)) {
      if (s.contains('CANC') || s.contains('ألغ')) return 'CANC';
      if (s.contains('SUSP') || s.contains('متو')) return 'SUSP';
      return 'PST';
    }

    const liveSet = {
      'LIVE',
      'IN_PLAY',
      'LIVE_MATCH',
      '1H',
      '2H',
      'ET',
      'P',
      'BT',
      'مباشر',
    };
    if (liveSet.contains(s)) return 'LIVE';

    if (s == 'HT' || s == 'HALF_TIME' || s == 'استراحة') return 'HT';

    final hasScores = homeScore != null && awayScore != null;
    final now = DateTime.now();

    if (date != null) {
      final dLocal = date.toLocal();
      final isPastDay = DateTime(dLocal.year, dLocal.month, dLocal.day)
          .isBefore(DateTime(now.year, now.month, now.day));

      // يوم سابق + نتيجة = انتهت
      if (isPastDay && hasScores) return 'FT';

      // يوم سابق ومضى أكثر من ساعتين
      if (isPastDay &&
          dLocal.isBefore(now.subtract(const Duration(hours: 2))) &&
          s != 'PST' &&
          s != 'CANC' &&
          s != 'SUSP' &&
          s != 'TBD') {
        return 'FT';
      }

      // نفس اليوم: مضى 2.5 ساعة + نتيجة وstatus ما زال NS
      if (hasScores &&
          dLocal
              .isBefore(now.subtract(const Duration(hours: 2, minutes: 30))) &&
          (s == 'NS' ||
              s == 'TBD' ||
              s == 'SCHEDULED' ||
              s == 'NOT STARTED' ||
              s.isEmpty)) {
        return 'FT';
      }
    }

    if (s.isEmpty) {
      if (hasScores && date != null) {
        final dLocal = date.toLocal();
        final isPastDay = DateTime(dLocal.year, dLocal.month, dLocal.day)
            .isBefore(DateTime(now.year, now.month, now.day));
        if (isPastDay) return 'FT';
      }
      return 'NS';
    }

    if (s == 'NS' ||
        s == 'TBD' ||
        s == 'SCHEDULED' ||
        s == 'NOT STARTED' ||
        s == 'لم تبدأ') {
      return 'NS';
    }

    return s;
  }

  static int _mapLeagueId(String leagueName) {
    if (leagueName.contains('أبطال أوروبا')) return 2;
    if (leagueName.contains('الأوروبي') && !leagueName.contains('أبطال')) {
      return 3;
    }
    if (leagueName.contains('الإنجليزي')) return 39;
    if (leagueName.contains('الإسباني')) return 140;
    if (leagueName.contains('الإيطالي')) return 135;
    if (leagueName.contains('الألماني')) return 78;
    if (leagueName.contains('الفرنسي')) return 61;
    if (leagueName.contains('المغربي') || leagueName.contains('البطولة')) {
      return 200;
    }
    if (leagueName.contains('روشن') || leagueName.contains('السعودي')) {
      return 307;
    }
    if (leagueName.contains('المصري')) return 233;
    return 99;
  }

  bool get isLive {
    return const [
      '1H',
      '2H',
      'HT',
      'ET',
      'P',
      'LIVE',
      'IN_PLAY',
    ].contains(status.trim().toUpperCase());
  }

  bool get isFinished {
    return const [
      'FT',
      'AET',
      'PEN',
      'ENDED',
      'FINISHED',
      'FINAL',
      'COMPLETE',
      'COMPLETED',
      'CLOSED',
      'AWARDED',
    ].contains(status.trim().toUpperCase());
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static int? _nullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    final str = value.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null' || str == '-') return null;
    return int.tryParse(str);
  }

  static String _toString(dynamic value) {
    return value?.toString() ?? '';
  }
}
