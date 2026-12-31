import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'match_details_screen.dart'; // MatchLineupData

/// نموذج بيانات لاعب واحد في التشكيلة أو دكة البدلاء
class LineupPlayer {
  final String name;
  final int? number;
  final String? photoUrl;
  final double? rating;
  final String? position;

  const LineupPlayer({
    required this.name,
    this.number,
    this.photoUrl,
    this.rating,
    this.position,
  });
}

/// نموذج تشكيلة فريق كامل
class TeamLineupModel {
  final String teamName;
  final String formation;
  final String coachName;
  final String? coachPhotoUrl;
  final List<LineupPlayer> startingXI;
  final List<LineupPlayer> substitutes;
  final bool isConfirmed;

  const TeamLineupModel({
    required this.teamName,
    required this.formation,
    required this.coachName,
    this.coachPhotoUrl,
    required this.startingXI,
    this.substitutes = const [],
    this.isConfirmed = false,
  });

  /// تحويل من MatchLineupData (أسماء نصية مثل "#10 Salah")
  factory TeamLineupModel.fromMatchLineupData({
    required String teamName,
    required MatchLineupData data,
    String coachName = '',
    String? coachPhotoUrl,
  }) {
    return TeamLineupModel(
      teamName: teamName,
      formation: data.formation.trim().isEmpty ? '' : data.formation.trim(),
      coachName: coachName.trim().isEmpty ? 'غير محدد' : coachName.trim(),
      coachPhotoUrl: coachPhotoUrl,
      startingXI: data.startXI.map(_parsePlayerString).toList(),
      substitutes: data.substitutes.map(_parsePlayerString).toList(),
      isConfirmed: data.isConfirmed,
    );
  }

  /// "#10 Mohamed Salah" أو "Mohamed Salah" أو "لاعب #12"
  static LineupPlayer _parsePlayerString(String raw) {
    final s = raw.trim();
    if (s.isEmpty) {
      return const LineupPlayer(name: 'لاعب');
    }

    // #10 Name
    final hashNum = RegExp(r'^#\s*(\d+)\s+(.+)$').firstMatch(s);
    if (hashNum != null) {
      return LineupPlayer(
        number: int.tryParse(hashNum.group(1)!),
        name: hashNum.group(2)!.trim(),
      );
    }

    // 10. Name  أو  10 - Name
    final dotted = RegExp(r'^(\d+)\s*[.\-–]\s*(.+)$').firstMatch(s);
    if (dotted != null) {
      return LineupPlayer(
        number: int.tryParse(dotted.group(1)!),
        name: dotted.group(2)!.trim(),
      );
    }

    // Name (#10)
    final trailing = RegExp(r'^(.+?)\s*\(#?\s*(\d+)\s*\)$').firstMatch(s);
    if (trailing != null) {
      return LineupPlayer(
        name: trailing.group(1)!.trim(),
        number: int.tryParse(trailing.group(2)!),
      );
    }

    return LineupPlayer(name: s);
  }
}

/// واجهة تبويب "التشكيلة" داخل صفحة تفاصيل المباراة
class LineupTabView extends StatefulWidget {
  final TeamLineupModel homeTeam;
  final TeamLineupModel awayTeam;
  final Color activePillColor;

  const LineupTabView({
    super.key,
    required this.homeTeam,
    required this.awayTeam,
    this.activePillColor = const Color(0xFF1E88E5),
  });

  @override
  State<LineupTabView> createState() => _LineupTabViewState();
}

class _LineupTabViewState extends State<LineupTabView> {
  bool _showHome = true;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedTeam = _showHome ? widget.homeTeam : widget.awayTeam;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TeamSwitcher(
              homeName: widget.homeTeam.teamName,
              awayName: widget.awayTeam.teamName,
              showHome: _showHome,
              isDark: isDark,
              activeColor: widget.activePillColor,
              onChanged: (isHome) => setState(() => _showHome = isHome),
            ),
            const SizedBox(height: 10),
            // شارة متوقعة / أساسية
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: selectedTeam.isConfirmed
                      ? const Color(0xFF1E88E5).withValues(alpha: 0.15)
                      : Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  selectedTeam.isConfirmed
                      ? 'التشكيلة الأساسية'
                      : 'التشكيلة المتوقعة',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: selectedTeam.isConfirmed
                        ? const Color(0xFF1E88E5)
                        : Colors.orange.shade800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _FootballPitchCard(team: selectedTeam),
            const SizedBox(height: 14),
            _CoachCard(
              coachName: selectedTeam.coachName,
              coachPhotoUrl: selectedTeam.coachPhotoUrl,
              isDark: isDark,
            ),
            if (selectedTeam.substitutes.isNotEmpty) ...[
              const SizedBox(height: 18),
              _BenchSection(
                substitutes: selectedTeam.substitutes,
                isDark: isDark,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TeamSwitcher extends StatelessWidget {
  final String homeName;
  final String awayName;
  final bool showHome;
  final bool isDark;
  final Color activeColor;
  final ValueChanged<bool> onChanged;

  const _TeamSwitcher({
    required this.homeName,
    required this.awayName,
    required this.showHome,
    required this.isDark,
    required this.activeColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isDark ? const Color(0xFF161D2B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFDDE3EA);
    final inactiveTextColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SwitcherButton(
              label: homeName,
              selected: showHome,
              activeColor: activeColor,
              inactiveTextColor: inactiveTextColor,
              onTap: () => onChanged(true),
            ),
          ),
          Expanded(
            child: _SwitcherButton(
              label: awayName,
              selected: !showHome,
              activeColor: activeColor,
              inactiveTextColor: inactiveTextColor,
              onTap: () => onChanged(false),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitcherButton extends StatelessWidget {
  final String label;
  final bool selected;
  final Color activeColor;
  final Color inactiveTextColor;
  final VoidCallback onTap;

  const _SwitcherButton({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.inactiveTextColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? Colors.white : inactiveTextColor,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _FootballPitchCard extends StatelessWidget {
  final TeamLineupModel team;

  const _FootballPitchCard({required this.team});

  List<List<LineupPlayer>> _buildFormationRows() {
    if (team.startingXI.isEmpty) return [];

    final goalkeeper = team.startingXI.first;
    final outfield = team.startingXI.skip(1).toList();

    if (outfield.isEmpty) {
      return [
        [goalkeeper],
      ];
    }

    final parsedCounts = team.formation
        .split('-')
        .map((part) => int.tryParse(part.trim()))
        .whereType<int>()
        .where((count) => count > 0)
        .toList();

    if (parsedCounts.isEmpty) {
      return [
        outfield,
        [goalkeeper],
      ];
    }

    final rows = <List<LineupPlayer>>[];
    int offset = 0;

    for (final count in parsedCounts) {
      if (offset >= outfield.length) break;
      final end = (offset + count).clamp(0, outfield.length);
      rows.add(outfield.sublist(offset, end));
      offset = end;
    }

    if (offset < outfield.length) {
      rows.add(outfield.sublist(offset));
    }

    final orderedRows = rows.reversed.toList();
    orderedRows.add([goalkeeper]);
    return orderedRows;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _buildFormationRows();

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 490,
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _FootballPitchPainter()),
            ),
            if (rows.isEmpty)
              const Center(
                child: Text(
                  'التشكيلة غير متاحة حالياً',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 22, 6, 18),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: rows.map((rowPlayers) {
                      return Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: rowPlayers.map((player) {
                            return Expanded(
                              child: _PlayerNode(player: player),
                            );
                          }).toList(),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            if (team.formation.trim().isNotEmpty)
              Positioned(
                bottom: 12,
                left: 12,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F272E).withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      team.formation,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerNode extends StatelessWidget {
  final LineupPlayer player;

  const _PlayerNode({required this.player});

  Color _ratingColor(double rating) {
    if (rating >= 7.0) return const Color(0xFF2E9E5B);
    if (rating >= 6.0) return const Color(0xFFD99B00);
    return const Color(0xFFDC2626);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(1.8),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: _PlayerAvatar(
                  imageUrl: player.photoUrl,
                  radius: 24,
                ),
              ),
              if (player.number != null)
                Positioned(
                  top: -2,
                  left: -4,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 20,
                      minHeight: 20,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F2429),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '${player.number}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              if (player.rating != null)
                Positioned(
                  bottom: -2,
                  right: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: _ratingColor(player.rating!),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      player.rating!.toStringAsFixed(1),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            player.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              shadows: [
                Shadow(
                  color: Color(0x99000000),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FootballPitchPainter extends CustomPainter {
  const _FootballPitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const stripeCount = 10;
    final stripeH = h / stripeCount;
    for (int i = 0; i < stripeCount; i++) {
      final paint = Paint()
        ..color =
            i.isEven ? const Color(0xFF337B56) : const Color(0xFF38825B);
      canvas.drawRect(Rect.fromLTWH(0, i * stripeH, w, stripeH), paint);
    }

    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;

    const m = 10.0;
    final cx = w / 2;
    final cy = h / 2;

    canvas.drawRect(Rect.fromLTWH(m, m, w - m * 2, h - m * 2), linePaint);
    canvas.drawLine(Offset(m, cy), Offset(w - m, cy), linePaint);
    canvas.drawCircle(Offset(cx, cy), w * 0.135, linePaint);
    canvas.drawCircle(Offset(cx, cy), 3, dotPaint);

    final penW = w * 0.56;
    final penH = h * 0.155;
    final goalBoxW = w * 0.28;
    final goalBoxH = h * 0.06;
    final spotOffset = h * 0.11;
    final arcRadius = w * 0.105;

    canvas.drawRect(Rect.fromLTWH(cx - penW / 2, m, penW, penH), linePaint);
    canvas.drawRect(
        Rect.fromLTWH(cx - goalBoxW / 2, m, goalBoxW, goalBoxH), linePaint);
    final topSpot = Offset(cx, m + spotOffset);
    canvas.drawCircle(topSpot, 2.5, dotPaint);

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, m + penH, w, h));
    canvas.drawCircle(topSpot, arcRadius, linePaint);
    canvas.restore();

    canvas.drawRect(
        Rect.fromLTWH(cx - penW / 2, h - m - penH, penW, penH), linePaint);
    canvas.drawRect(
      Rect.fromLTWH(cx - goalBoxW / 2, h - m - goalBoxH, goalBoxW, goalBoxH),
      linePaint,
    );
    final bottomSpot = Offset(cx, h - m - spotOffset);
    canvas.drawCircle(bottomSpot, 2.5, dotPaint);

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h - m - penH));
    canvas.drawCircle(bottomSpot, arcRadius, linePaint);
    canvas.restore();

    const cornerR = 10.0;
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(m, m), radius: cornerR),
      0,
      math.pi / 2,
      false,
      linePaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(w - m, m), radius: cornerR),
      math.pi / 2,
      math.pi / 2,
      false,
      linePaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(w - m, h - m), radius: cornerR),
      math.pi,
      math.pi / 2,
      false,
      linePaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(m, h - m), radius: cornerR),
      -math.pi / 2,
      math.pi / 2,
      false,
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CoachCard extends StatelessWidget {
  final String coachName;
  final String? coachPhotoUrl;
  final bool isDark;

  const _CoachCard({
    required this.coachName,
    this.coachPhotoUrl,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isDark ? const Color(0xFF161D2B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFDDE3EA);
    final titleColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final nameColor = isDark ? Colors.white : const Color(0xFF0F172A);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: borderColor, width: 1.5),
            ),
            child: _PlayerAvatar(
              imageUrl: coachPhotoUrl,
              radius: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المدرب',
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  coachName,
                  style: TextStyle(
                    color: nameColor,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BenchSection extends StatelessWidget {
  final List<LineupPlayer> substitutes;
  final bool isDark;

  const _BenchSection({
    required this.substitutes,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isDark ? const Color(0xFF161D2B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFDDE3EA);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Text(
            'دكة البدلاء (${substitutes.length})',
            style: TextStyle(
              color: textColor,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: substitutes.length,
            separatorBuilder: (_, __) => Divider(
              height: 1,
              color: borderColor,
              indent: 14,
              endIndent: 14,
            ),
            itemBuilder: (context, index) {
              final player = substitutes[index];
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    _PlayerAvatar(imageUrl: player.photoUrl, radius: 19),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            player.name,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (player.position != null)
                            Text(
                              player.position!,
                              style: TextStyle(
                                color: mutedColor,
                                fontSize: 11.5,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (player.number != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '#${player.number}',
                          style: TextStyle(
                            color: mutedColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PlayerAvatar extends StatelessWidget {
  final String? imageUrl;
  final double radius;

  const _PlayerAvatar({
    required this.imageUrl,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) {
    final hasUrl = imageUrl != null && imageUrl!.trim().isNotEmpty;
    final diameter = radius * 2;

    return ClipOval(
      child: SizedBox(
        width: diameter,
        height: diameter,
        child: hasUrl
            ? Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                errorBuilder: (_, __, ___) => _placeholder(diameter),
              )
            : _placeholder(diameter),
      ),
    );
  }

  Widget _placeholder(double diameter) {
    return Container(
      color: const Color(0xFFCFD8DC),
      alignment: Alignment.center,
      child: Icon(
        Icons.person,
        color: const Color(0xFF455A64),
        size: diameter * 0.62,
      ),
    );
  }
}
