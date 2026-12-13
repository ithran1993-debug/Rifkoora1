import 'package:flutter/material.dart';
import 'news_model.dart';

class NewsScreen extends StatefulWidget {
  final List<NewsArticle> articles;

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

  DateTime _parseDateSafe(dynamic rawDate) {
    if (rawDate is DateTime) return rawDate;
    final str = (rawDate ?? '').toString().trim();
    if (str.isEmpty) return DateTime.fromMillisecondsSinceEpoch(0);
    return DateTime.tryParse(str) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  List<NewsArticle> _prepareLatestFirst(List<NewsArticle> source) {
    final filtered = selectedCategory == 0
        ? List<NewsArticle>.from(source)
        : source.where((item) {
            final cat = (item.category ?? '').toString().trim();
            return cat == categories[selectedCategory];
          }).toList();

    filtered.sort((a, b) {
      final da = _parseDateSafe(a.publishedAt);
      final db = _parseDateSafe(b.publishedAt);
      return db.compareTo(da);
    });

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final orderedNews = _prepareLatestFirst(widget.articles);
    final NewsArticle? leadArticle =
        orderedNews.isNotEmpty ? orderedNews.first : null;
    final List<NewsArticle> latestList =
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
                  if (leadArticle != null)
                    Container(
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
                            child: (leadArticle.imageUrl ?? '').trim().isNotEmpty
                                ? Image.network(
                                    leadArticle.imageUrl!.trim(),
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
                                  text: (leadArticle.category ?? '').trim().isNotEmpty
                                      ? leadArticle.category!.trim()
                                      : 'أخبار كرة القدم',
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  leadArticle.title ?? 'تابع آخر أخبار كرة القدم',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Text(
                                  leadArticle.summary ??
                                      'ستظهر هنا أهم الأخبار والتقارير والتحليلات فور ربط مصدر الأخبار.',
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
                    )
                  else
                    Container(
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
                            child: Icon(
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
                                const _NewsLabel(text: 'أخبار كرة القدم'),
                                const SizedBox(height: 10),
                                const Text(
                                  'تابع آخر أخبار كرة القدم',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Text(
                                  'ستظهر هنا أهم الأخبار والتقارير والتحليلات فور ربط مصدر الأخبار.',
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
                    ),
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
                              text: (item.category ?? '').trim().isNotEmpty
                                  ? item.category!.trim()
                                  : 'أخبار كرة القدم',
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item.title ?? '',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if ((item.summary ?? '').trim().isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                item.summary!.trim(),
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.6,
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
