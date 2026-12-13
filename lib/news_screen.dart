import 'package:flutter/material.dart';
import 'news_model.dart';

class NewsScreen extends StatefulWidget {
  final List<FootballNews> articles;

  const NewsScreen({
    super.key,
    this.articles = const [],
  });

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  int selectedCategory = 0;

  final List<String> categories = [
    'الكل',
    'أخبار محلية',
    'أخبار عالمية',
    'انتقالات',
    'منتخبات',
  ];

  DateTime? _tryParseNewsDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final direct = DateTime.tryParse(trimmed);
    if (direct != null) return direct;

    final normalized = trimmed.replaceAll('/', '-');
    final parts = normalized.split('-');
    if (parts.length == 3) {
      final a = int.tryParse(parts[0]);
      final b = int.tryParse(parts[1]);
      final c = int.tryParse(parts[2]);
      if (a != null && b != null && c != null) {
        if (parts[0].length == 4) {
          return DateTime.tryParse(
            '${a.toString().padLeft(4, '0')}-${b.toString().padLeft(2, '0')}-${c.toString().padLeft(2, '0')}',
          );
        }
        if (parts[2].length == 4) {
          return DateTime.tryParse(
            '${c.toString().padLeft(4, '0')}-${b.toString().padLeft(2, '0')}-${a.toString().padLeft(2, '0')}',
          );
        }
      }
    }
    return null;
  }

  List<FootballNews> _prepareLatestFirst(List<FootballNews> source) {
    final filtered = selectedCategory == 0
        ? List<FootballNews>.from(source)
        : source.where((item) {
            final selectedLabel = categories[selectedCategory];
            final haystack =
                '${item.title} ${item.description} ${item.source}';
            return haystack.contains(selectedLabel);
          }).toList();

    if (filtered.length <= 1) return filtered;

    final indexed = filtered.asMap().entries.toList();
    final hasValidDates =
        indexed.any((e) => _tryParseNewsDate(e.value.publishedAt) != null);

    if (hasValidDates) {
      indexed.sort((a, b) {
        final da = _tryParseNewsDate(a.value.publishedAt);
        final db = _tryParseNewsDate(b.value.publishedAt);
        if (da != null && db != null) {
          final cmp = db.compareTo(da);
          if (cmp != 0) return cmp;
          return b.key.compareTo(a.key);
        }
        if (da != null) return -1;
        if (db != null) return 1;
        return b.key.compareTo(a.key);
      });
      return indexed.map((e) => e.value).toList();
    }

    return filtered.reversed.toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final orderedNews = _prepareLatestFirst(widget.articles);
    final FootballNews? leadArticle =
        orderedNews.isNotEmpty ? orderedNews.first : null;
    final List<FootballNews> latestList =
        orderedNews.length > 1 ? orderedNews.sublist(1) : const [];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Column(
          children: [
            // رأس الصفحة
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Icon(
                    Icons.newspaper_rounded,
                    color: primary,
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'أخبار كرة القدم',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.search_rounded),
                  ),
                ],
              ),
            ),

            // التصنيفات
            SizedBox(
              height: 48,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: categories.length,
                itemBuilder: (context, index) {
                  final selected = selectedCategory == index;

                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        selectedCategory = index;
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 5,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 17,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? primary : theme.cardColor,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Text(
                        categories[index],
                        style: TextStyle(
                          color: selected
                              ? Colors.white
                              : theme.colorScheme.onSurface,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 12),

            // محتوى الأخبار (الأحدث دائماً في الأعلى)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 5, 16, 25),
                children: [
                  const Text(
                    'الخبر الرئيسي',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildLeadCard(context, leadArticle, primary),
                  const SizedBox(height: 25),
                  const Text(
                    'أحدث الأخبار',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (latestList.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: theme.dividerColor.withOpacity(0.2),
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.article_outlined,
                            size: 48,
                            color: primary,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'لا توجد أخبار حالياً',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            'سيتم عرض الأخبار هنا عند ربط خدمة الأخبار بلوحة التحكم أو بمصدر إخباري.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.6,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...latestList.map(
                      (item) => Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: theme.cardColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: theme.dividerColor.withOpacity(0.2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _NewsLabel(
                              text: item.source.isNotEmpty
                                  ? item.source
                                  : 'أخبار كرة القدم',
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (item.description.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                item.description,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.6,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            if (item.publishedAt.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                item.publishedAt,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeadCard(
    BuildContext context,
    FootballNews? article,
    Color primary,
  ) {
    final theme = Theme.of(context);
    final hasImage = article != null && article.imageUrl.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.dividerColor.withOpacity(0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 155,
            width: double.infinity,
            decoration: BoxDecoration(
              color: primary.withOpacity(0.10),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: hasImage
                ? Image.network(
                    article.imageUrl.trim(),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Icon(
                      Icons.sports_soccer_rounded,
                      size: 65,
                      color: primary,
                    ),
                  )
                : Icon(
                    Icons.sports_soccer_rounded,
                    size: 65,
                    color: primary,
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _NewsLabel(
                  text: (article != null && article.source.isNotEmpty)
                      ? article.source
                      : 'أخبار كرة القدم',
                ),
                const SizedBox(height: 10),
                Text(
                  (article != null && article.title.isNotEmpty)
                      ? article.title
                      : 'تابع آخر أخبار كرة القدم',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  (article != null && article.description.isNotEmpty)
                      ? article.description
                      : 'ستظهر هنا أهم الأخبار والتقارير والتحليلات فور ربط مصدر الأخبار.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.7,
                    color: theme.colorScheme.onSurfaceVariant,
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

class _NewsLabel extends StatelessWidget {
  final String text;

  const _NewsLabel({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
