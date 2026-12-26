import 'package:flutter/material.dart';

class MatchCard extends StatelessWidget {
  final String competition;
  final String homeTeam;
  final String awayTeam;
  final String homeLogo;
  final String awayLogo;
  final String time;
  final String homeScore;
  final String awayScore;
  final bool isLive;
  final String status;
  final VoidCallback? onTap;

  const MatchCard({
    super.key,
    required this.competition,
    required this.homeTeam,
    required this.awayTeam,
    required this.homeLogo,
    required this.awayLogo,
    required this.time,
    required this.homeScore,
    required this.awayScore,
    this.isLive = false,
    this.status = '',
    this.onTap,
  });

  String _normalizedStatus() {
    final raw = status.trim().toUpperCase();
    if (const {
      'FT',
      'AET',
      'PEN',
      'FINISHED',
      'COMPLETE',
      'COMPLETED',
      'FINAL',
      'CLOSED',
      'انتهت',
    }.contains(raw)) {
      return 'FT';
    }
    if (isLive ||
        const {
          'LIVE',
          'IN_PLAY',
          'PAUSED',
          'HT',
          '1H',
          '2H',
          'ET',
          'BT',
          'P',
          'مباشر',
        }.contains(raw)) {
      return 'LIVE';
    }
    if (const {'NS', 'SCHEDULED', 'TBD', 'لم تبدأ'}.contains(raw)) {
      return 'NS';
    }
    return raw;
  }

  String _statusLabel(String normalized) {
    switch (normalized) {
      case 'LIVE':
        return status.trim().isNotEmpty ? status.trim() : 'مباشر';
      case 'FT':
        return 'انتهت';
      case 'NS':
        return time.trim().isNotEmpty ? time.trim() : 'لم تبدأ';
      default:
        return status.trim().isNotEmpty ? status.trim() : time.trim();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final normalized = _normalizedStatus();
    final showLiveBadge = isLive || normalized == 'LIVE';
    final hasScore = homeScore.trim().isNotEmpty && awayScore.trim().isNotEmpty;
    final centerTopText = (normalized == 'NS' && !hasScore)
        ? (time.trim().isNotEmpty ? time.trim() : 'لم تبدأ')
        : '${homeScore.trim().isEmpty ? '0' : homeScore.trim()} - ${awayScore.trim().isEmpty ? '0' : awayScore.trim()}';

    final cardContent = Container(
      margin: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161B22) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF30363D) : const Color(0xFFE5E7EB),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                Icons.emoji_events_outlined,
                size: 16,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  competition,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (showLiveBadge)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE5E5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'مباشر',
                    style: TextStyle(
                      color: Color(0xFFE53935),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _TeamInfo(
                  name: homeTeam,
                  logo: homeLogo,
                ),
              ),
              Column(
                children: [
                  Text(
                    centerTopText,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _statusLabel(normalized),
                    style: TextStyle(
                      fontSize: 11,
                      color: showLiveBadge
                          ? const Color(0xFFE53935)
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Expanded(
                child: _TeamInfo(
                  name: awayTeam,
                  logo: awayLogo,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(
            color: isDark ? const Color(0xFF30363D) : const Color(0xFFE5E7EB),
            height: 1,
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.bar_chart,
                size: 16,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 5),
              Text(
                'تفاصيل المباراة',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (onTap == null) {
      return cardContent;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: cardContent,
      ),
    );
  }
}

class _TeamInfo extends StatelessWidget {
  final String name;
  final String logo;

  const _TeamInfo({
    required this.name,
    required this.logo,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: 42,
          height: 42,
          child: logo.isEmpty
              ? const Icon(Icons.shield_outlined, size: 36)
              : Image.network(
                  logo,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return const Icon(
                      Icons.shield_outlined,
                      size: 36,
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
