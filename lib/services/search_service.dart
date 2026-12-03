import 'dart:convert';

import 'package:http/http.dart' as http;

/// Web search via the DuckDuckGo Instant Answers API — no key needed.
/// https://api.duckduckgo.com/?q=...&format=json
class SearchService {
  static Future<SearchResult> search(String query) async {
    final uri = Uri.parse('https://api.duckduckgo.com/').replace(
      queryParameters: {
        'q': query,
        'format': 'json',
        'no_html': '1',
        'skip_disambig': '1',
      },
    );
    final res = await http.get(uri).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('ಹುಡುಕಾಟ ವಿಫಲವಾಯಿತು (HTTP ${res.statusCode}).');
    }
    final Map<String, dynamic> data = jsonDecode(res.body);
    final abstractText = (data['AbstractText'] as String?)?.trim() ?? '';
    final abstractUrl = (data['AbstractURL'] as String?)?.trim() ?? '';
    final topics = <SearchTopic>[];
    final related = data['RelatedTopics'] as List<dynamic>? ?? [];
    for (final item in related) {
      if (topics.length >= 6) break;
      if (item is Map<String, dynamic>) {
        // Nested category groups have a 'Topics' list instead of 'Text'.
        final nested = item['Topics'] as List<dynamic>?;
        if (nested != null) {
          for (final sub in nested) {
            if (topics.length >= 6) break;
            if (sub is Map<String, dynamic>) {
              final text = (sub['Text'] as String?)?.trim() ?? '';
              final url = (sub['FirstURL'] as String?)?.trim() ?? '';
              if (text.isNotEmpty) topics.add(SearchTopic(text, url));
            }
          }
          continue;
        }
        final text = (item['Text'] as String?)?.trim() ?? '';
        final url = (item['FirstURL'] as String?)?.trim() ?? '';
        if (text.isNotEmpty) topics.add(SearchTopic(text, url));
      }
    }
    return SearchResult(
      query: query,
      abstractText: abstractText,
      abstractUrl: abstractUrl,
      topics: topics,
    );
  }
}

class SearchResult {
  SearchResult({
    required this.query,
    required this.abstractText,
    required this.abstractUrl,
    required this.topics,
  });

  final String query;
  final String abstractText;
  final String abstractUrl;
  final List<SearchTopic> topics;

  bool get isEmpty => abstractText.isEmpty && topics.isEmpty;

  /// Plain-text block fed to the chat model when the user asks for a summary.
  String get asContext {
    final buf = StringBuffer('Web search results for "$query":\n');
    if (abstractText.isNotEmpty) buf.writeln('Summary: $abstractText');
    for (final t in topics) {
      buf.writeln('- ${t.text}');
    }
    return buf.toString();
  }
}

class SearchTopic {
  SearchTopic(this.text, this.url);
  final String text;
  final String url;
}
