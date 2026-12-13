class FootballNews {
  final String id;
  final String title;
  final String description;
  final String imageUrl;
  final String source;
  final String articleUrl;
  final String publishedAt;

  const FootballNews({
    required this.id,
    required this.title,
    required this.description,
    required this.imageUrl,
    required this.source,
    required this.articleUrl,
    required this.publishedAt,
  });

  DateTime? get parsedDate {
    final trimmed = publishedAt.trim();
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

  factory FootballNews.fromJson(Map<String, dynamic> json) {
    return FootballNews(
      id: _read(json, ['id', 'news_id']),
      title: _read(json, ['title', 'name']),
      description: _read(json, ['description', 'content', 'summary']),
      imageUrl: _read(json, ['image', 'image_url', 'thumbnail']),
      source: _readSource(json, ['source', 'author']),
      articleUrl: _read(json, ['url', 'link', 'article_url']),
      publishedAt: _read(json, ['published_at', 'date', 'created_at']),
    );
  }

  static String _readSource(
    Map<String, dynamic> json,
    List<String> keys,
  ) {
    for (final key in keys) {
      final value = json[key];
      if (value is Map && value['name'] != null) {
        final name = value['name'].toString().trim();
        if (name.isNotEmpty) return name;
      }
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return '';
  }

  static String _read(
    Map<String, dynamic> json,
    List<String> keys,
  ) {
    for (final key in keys) {
      final value = json[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }

    return '';
  }
}
