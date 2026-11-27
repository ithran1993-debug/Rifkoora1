import 'dart:core' as core;
import 'package:flutter/material.dart';
import 'app_config.dart';

class MatchDetailsPage extends StatefulWidget {
  final dynamic match;
  final bool isDark;
  final bool isLive;
  final String liveMinute;
  final String localTime;
  final List<dynamic> leagueStandings;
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await widget.onLoadDetails();
    if (!mounted) return;
    setState(() => _loadingDetails = false);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final d = m['details'] is core.Map ? m['details'] as core.Map : {};
    final events = d['events'] is List ? d['events'] as List : [];
    final goalsList = events.where((e) => e['type'] == 'goal').toList();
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
          child: Column(
            children: [
              Container(
                color: const Color(0xFF121518),
                padding: const EdgeInsets.only(top: 8, left: 12, right: 12),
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
                            m['league']?.toString() ?? '',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              _bigLogo(m['homeLogo']?.toString()),
                              const SizedBox(height: 8),
                              Text(
                                m['home']?.toString() ?? '',
                                textAlign: TextAlign.center,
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
                                        color: Colors.redAccent.withOpacity(0.5))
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
                                        : (status == 'FT' ? 'انتهت' : 'لم تبدأ'),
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
                              _bigLogo(m['awayLogo']?.toString()),
                              const SizedBox(height: 8),
                              Text(
                                m['away']?.toString() ?? '',
                                textAlign: TextAlign.center,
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
                                    .where((g) => g['isHome'] == true)
                                    .map((g) => Text(
                                          "${g['player']} ${g['time']}",
                                          style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11.5),
                                        ))
                                    .toList(),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: Icon(Icons.sports_soccer,
                                  size: 14, color: Colors.white54),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: goalsList
                                    .where((g) => g['isHome'] != true)
                                    .map((g) => Text(
                                          "${g['player']} ${g['time']}",
                                          style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11.5),
                                        ))
                                    .toList(),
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
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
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
                                  color: active ? Colors.white : Colors.white54,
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

  Widget _buildSubTabBody(core.Map d) {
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

  Widget _buildEventsView(core.Map d) {
    final events = d['events'] is List ? d['events'] as List : [];
    if (events.isEmpty) {
      return const Center(
        child: Text('لا توجد أحداث مسجلة لهذه المباراة حتى الآن.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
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
                        '${e['player']} (${e['time']})',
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
                        '(${e['time']}) ${e['player']}',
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

  Widget _buildMatchInfoView(core.Map d) {
    final m = widget.match;
    final items = <core.Map<String, String>>[
      {'label': '🏆 البطولة', 'value': m['league']?.toString() ?? '-'},
      if ((d['round'] ?? '').toString().isNotEmpty)
        {'label': '📌 الجولة', 'value': d['round'].toString()},
      {'label': '📅 التاريخ', 'value': m['date']?.toString() ?? '-'},
      {'label': '⏰ التوقيت', 'value': widget.localTime},
      if ((d['stadium'] ?? m['stadium'] ?? '').toString().isNotEmpty)
        {
          'label': '🏟️ الملعب',
          'value': (d['stadium'] ?? m['stadium']).toString()
        },
      if ((m['channel'] ?? '').toString().isNotEmpty)
        {'label': '📺 القناة الناقلة', 'value': m['channel'].toString()},
      if ((m['commentator'] ?? '').toString().isNotEmpty)
        {'label': '🎙️ المعلق', 'value': m['commentator'].toString()},
      if ((d['referee'] ?? '').toString().isNotEmpty)
        {'label': '🏁 حكم المباراة', 'value': d['referee'].toString()},
    ];

    return ListView(
      padding: const EdgeInsets.all(14),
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
                    Text(row['label']!,
                        style: const TextStyle(
                            color: AppConfig.textGray,
                            fontWeight: FontWeight.bold)),
                    Flexible(
                      child: Text(
                        row['value']!,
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

  Widget _buildTacticalLineupView(core.Map d) {
    final lineups = d['lineups'] is core.Map ? d['lineups'] as core.Map : {};
    final teamData =
        _selectedHomeLineup ? (lineups['home'] ?? {}) : (lineups['away'] ?? {});
    final starters =
        teamData['starters'] is List ? teamData['starters'] as List : [];
    final bench = teamData['bench'] is List ? teamData['bench'] as List : [];
    final coach = teamData['coach'] is core.Map ? teamData['coach'] : null;
    final formation = teamData['formation']?.toString() ?? '';

    return ListView(
      padding: const EdgeInsets.all(14),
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
                      widget.match['home']?.toString() ?? 'المضيف',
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
                      widget.match['away']?.toString() ?? 'الضيف',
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
        const SizedBox(height: 14),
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
                'لم تُعلن التشكيلة الرسمية لهذه المباراة بعد.',
                style: TextStyle(color: AppConfig.textGray),
              ),
            ),
          )
        else ...[
          _buildPitchWidget(starters, formation),
          const SizedBox(height: 14),
          if (coach != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppConfig.borderColor),
              ),
              child: Row(
                children: [
                  _playerAvatar(coach['photo']?.toString(), radius: 22),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('المدرب',
                          style: TextStyle(
                              color: AppConfig.textGray, fontSize: 12)),
                      const SizedBox(height: 2),
                      Text(
                        coach['name']?.toString() ?? '',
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
                            '${b['number']}',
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
                        if ((b['rating'] ?? '').toString().isNotEmpty)
                          _ratingBadge(b['rating'].toString()),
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

  Widget _buildPitchWidget(List<dynamic> starters, String formation) {
    final rows = _groupPlayersIntoRows(starters, formation);

    return Container(
      height: 440,
      decoration: BoxDecoration(
        color: const Color(0xFF3B7A57),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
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
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: rows.map((rowPlayers) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: rowPlayers
                      .map((p) => Expanded(child: _buildPlayerNode(p)))
                      .toList(),
                );
              }).toList(),
            ),
          ),
          if (formation.isNotEmpty)
            Positioned(
              bottom: 12,
              right: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  formation,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<List<dynamic>> _groupPlayersIntoRows(
      List<dynamic> starters, String formation) {
    final hasCoords =
        starters.every((p) => p['pitchY'] != null && p['pitchX'] != null);
    if (hasCoords) {
      final sorted = List<dynamic>.from(starters)
        ..sort((a, b) =>
            ((b['pitchY'] as num?) ?? 0).compareTo((a['pitchY'] as num?) ?? 0));
      final grouped = <List<dynamic>>[];
      for (final p in sorted) {
        final y = (p['pitchY'] as num).toDouble();
        if (grouped.isEmpty ||
            ((grouped.last.first['pitchY'] as num).toDouble() - y).abs() > 12) {
          grouped.add([p]);
        } else {
          grouped.last.add(p);
        }
      }
      for (final r in grouped) {
        r.sort((a, b) =>
            ((a['pitchX'] as num?) ?? 0).compareTo((b['pitchX'] as num?) ?? 0));
      }
      return grouped;
    }

    final parts = formation
        .split('-')
        .map((s) => int.tryParse(s.trim()) ?? 0)
        .where((n) => n > 0)
        .toList();
    if (parts.isNotEmpty && starters.length >= 11) {
      final gk = [starters.first];
      final outfield = starters.sublist(1);
      final lines = <List<dynamic>>[gk];
      int cursor = 0;
      for (final count in parts) {
        final end = (cursor + count).clamp(0, outfield.length);
        lines.add(outfield.sublist(cursor, end));
        cursor = end;
      }
      return lines.reversed.toList();
    }

    if (starters.length >= 11) {
      return [
        starters.sublist(8, 11),
        starters.sublist(5, 8),
        starters.sublist(1, 5),
        [starters[0]],
      ];
    }
    return [starters];
  }

  Widget _buildPlayerNode(dynamic p) {
    final name = (p['name'] ?? '').toString().trim();
    final shortName = name.split(' ').length > 2
        ? '${name.split(' ').first} ${name.split(' ').last}'
        : name;
    final number = p['number']?.toString() ?? '';
    final rating = p['rating']?.toString() ?? '';
    final photo = p['photo']?.toString() ?? '';
    final hasGoal = p['hasGoal'] == true;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 58,
          height: 46,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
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
                          size: 26,
                        ),
                      )
                    : const Icon(Icons.person,
                        color: Color(0xFF475569), size: 26),
              ),
              if (number.isNotEmpty)
                Positioned(
                  top: 0,
                  right: 2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.75),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      number,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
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
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            shadows: [
              Shadow(color: Colors.black87, blurRadius: 3),
            ],
          ),
        ),
      ],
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
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildStatsView(core.Map d) {
    final stats = d['stats'] is List ? d['stats'] as List : [];
    if (stats.isEmpty) {
      return const Center(
        child: Text('لا تتوفر إحصائيات لهذه المباراة حالياً.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(14),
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

  Widget _buildH2HView(core.Map d) {
    final h2h = d['h2h'] is List ? d['h2h'] as List : [];
    if (h2h.isEmpty) {
      return const Center(
        child: Text('لا تتوفر سجلات مواجهات سابقة حالياً.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(14),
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
                      '${item['scoreHome']} - ${item['scoreAway']}',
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

  Widget _buildMiniStandingsView() {
    if (widget.leagueStandings.isEmpty) {
      return const Center(
        child: Text('لا يتوفر جدول ترتيب لهذه البطولة.',
            style: TextStyle(color: AppConfig.textGray)),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppConfig.borderColor),
          ),
          child: Column(
            children: widget.leagueStandings.map((r) {
              final isMatchTeam = r['team'] == widget.match['home'] ||
                  r['team'] == widget.match['away'];
              return Container(
                color:
                    isMatchTeam ? AppConfig.primaryBlue.withOpacity(0.08) : null,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text('${r['rank']}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    Expanded(
                      child: Text(
                        r['team']?.toString() ?? '',
                        style: TextStyle(
                          fontWeight:
                              isMatchTeam ? FontWeight.w900 : FontWeight.bold,
                          color: isMatchTeam ? AppConfig.primaryBlue : null,
                        ),
                      ),
                    ),
                    Text('لعب ${r['played']}  •  ',
                        style: const TextStyle(
                            color: AppConfig.textGray, fontSize: 12)),
                    Text('${r['points']} نقطة',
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
      ..color = Colors.white.withOpacity(0.28)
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
