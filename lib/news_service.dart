import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'news_model.dart';

class NewsService {
  NewsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<FootballNews>> fetchNews({
    required Uri endpoint,
  }) async {
    final response = await _client
        .get(
          endpoint,
          headers: {
            'Accept': 'application/json',
          },
        )
        .timeout(ApiConfig.timeout);

    if (response.statusCode != 200) {
      throw Exception(
        'تعذر جلب الأخبار. رمز الاستجابة: ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes),
    );

    if (decoded is List) {
      return _convertList(decoded);
    }

    if (decoded is! Map) {
      throw Exception('صيغة بيانات الأخبار غير صحيحة.');
    }

    final data = Map<String, dynamic>.from(decoded);

    final errors = data['errors'];
    if (errors is Map && errors.isNotEmpty) {
      throw Exception('أعاد السيرفر خطأ في طلب الأخبار.');
    }

    dynamic items;

    for (final key in [
      'news',
      'data',
      'items',
      'results',
      'articles',
    ]) {
      if (data[key] is List) {
        items = data[key];
        break;
      }
    }

    if (items == null) {
      throw Exception('لم يتم العثور على قائمة الأخبار.');
    }

    return _convertList(items as List);
  }

  List<FootballNews> _convertList(List items) {
    final result = <FootballNews>[];

    for (final item in items) {
      if (item is! Map) continue;
      try {
        final news = FootballNews.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (news.title.isNotEmpty) {
          result.add(news);
        }
      } catch (_) {
        // تجاهل العنصر التالف أو غير المتوافق بدلاً من إسقاط القائمة بالكامل
      }
    }

    if (result.length <= 1) return result;

    final indexed = result.asMap().entries.toList();
    final hasValidDates = indexed.any((e) => e.value.parsedDate != null);

    if (hasValidDates) {
      indexed.sort((a, b) {
        final da = a.value.parsedDate;
        final db = b.value.parsedDate;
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

    // إذا لم تتوفر تواريخ في الأخبار، نعكس القائمة لتظهر الإضافات الأحدث أولاً
    return result.reversed.toList();
  }

  void dispose() {
    _client.close();
  }
}
