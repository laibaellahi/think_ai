import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Data model for a single trending topic
// ─────────────────────────────────────────────────────────────────────────────
class TrendingItem {
  final String title;
  final String traffic; // e.g. "500K+" — empty string if not available
  final String newsUrl; // deeplink to Google News article
  final String picture; // thumbnail URL — empty string if not available

  const TrendingItem({
    required this.title,
    required this.traffic,
    required this.newsUrl,
    required this.picture,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Supported countries for the country picker
// ─────────────────────────────────────────────────────────────────────────────
class TrendingCountry {
  final String code; // ISO 3166-1 alpha-2
  final String name;
  final String flag; // emoji flag

  const TrendingCountry({
    required this.code,
    required this.name,
    required this.flag,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// TrendingHelper
// ─────────────────────────────────────────────────────────────────────────────
class TrendingHelper {
  // ── Supported countries ───────────────────────────────────────────────────
  static const List<TrendingCountry> supportedCountries = [
    TrendingCountry(code: 'PK', name: 'Pakistan',       flag: '🇵🇰'),
    TrendingCountry(code: 'US', name: 'United States',  flag: '🇺🇸'),
    TrendingCountry(code: 'IN', name: 'India',          flag: '🇮🇳'),
    TrendingCountry(code: 'GB', name: 'United Kingdom', flag: '🇬🇧'),
    TrendingCountry(code: 'DE', name: 'Germany',        flag: '🇩🇪'),
    TrendingCountry(code: 'FR', name: 'France',         flag: '🇫🇷'),
    TrendingCountry(code: 'JP', name: 'Japan',          flag: '🇯🇵'),
    TrendingCountry(code: 'AU', name: 'Australia',      flag: '🇦🇺'),
  ];

  // ── Per-country cache ─────────────────────────────────────────────────────
  static final Map<String, List<TrendingItem>> _cache     = {};
  static final Map<String, DateTime>           _cacheTime = {};

  static const Duration _cacheDuration = Duration(hours: 3);

  // ── Public helpers ────────────────────────────────────────────────────────
  static bool isCacheStale(String countryCode) {
    final time = _cacheTime[countryCode];
    if (time == null) return true;
    return DateTime.now().difference(time) > _cacheDuration;
  }

  static DateTime? lastFetchedAt(String countryCode) =>
      _cacheTime[countryCode];

  static void clearCache([String? countryCode]) {
    if (countryCode != null) {
      _cache.remove(countryCode);
      _cacheTime.remove(countryCode);
    } else {
      _cache.clear();
      _cacheTime.clear();
    }
  }

  // ── Main fetch ────────────────────────────────────────────────────────────
  //
  // WHY the User-Agent header is required:
  // Google Trends returns a 301/403 or empty body when the request looks like
  // a mobile app (the default Dart http User-Agent is "Dart/x.x (dart:io)").
  // Spoofing a desktop Chrome UA makes the server return the real RSS feed.
  //
  // We try TWO endpoints:
  //   1. daily trending searches (most reliable)
  //   2. realtime trending searches (fallback if daily is blocked)
  // ─────────────────────────────────────────────────────────────────────────
  static Future<List<TrendingItem>> fetchTrending({
    String countryCode = 'PK',
    bool   forceRefresh = false,
    int    maxItems     = 10,
  }) async {
    final code = countryCode.toUpperCase();

    if (!forceRefresh && !isCacheStale(code)) {
      return _cache[code]!;
    }

    final endpoints = [
        'https://news.google.com/rss?hl=en-$code&gl=$code&ceid=$code:en',
    ];

    // Spoof a desktop Chrome browser — required to get real RSS from Google.
    final headers = {
      'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
          'AppleWebKit/537.36 (KHTML, like Gecko) '
          'Chrome/124.0.0.0 Safari/537.36',
      'Accept':          'application/rss+xml, application/xml, text/xml, */*',
      'Accept-Language': 'en-US,en;q=0.9',
      'Cache-Control':   'no-cache',
      'Pragma':          'no-cache',
    };

    for (final endpoint in endpoints) {
      try {
        final response = await http
            .get(Uri.parse(endpoint), headers: headers)
            .timeout(const Duration(seconds: 10));

        if (response.statusCode != 200) continue;

        final body = response.body;
        if (body.isEmpty || !body.contains('<item>')) continue;

        final document = XmlDocument.parse(body);
        final items    = _parseItems(document, maxItems);

        if (items.isNotEmpty) {
          _cache[code]     = items;
          _cacheTime[code] = DateTime.now();
          return items;
        }
      } catch (_) {
        continue; // try the next endpoint
      }
    }

    // All endpoints failed — return stale cache or static fallback.
    return _cache[code] ?? _fallback();
  }

  // ── XML parsing ───────────────────────────────────────────────────────────
  static List<TrendingItem> _parseItems(XmlDocument doc, int maxItems) {
    final results = <TrendingItem>[];

    for (final item in doc.findAllElements('item')) {
      final title = _text(item, 'title');
      if (title.isEmpty) continue;

      // Traffic — try namespace-prefixed first, then without prefix.
      String traffic = _text(item, 'ht:approx_traffic');
      if (traffic.isEmpty) traffic = _text(item, 'approx_traffic');

      // URL — prefer ht:news_item_url, fall back to <link>.
      String newsUrl = _text(item, 'ht:news_item_url');
      if (newsUrl.isEmpty) newsUrl = _text(item, 'link');

      // Picture — try both common tag names.
      String picture = _text(item, 'ht:picture');
      if (picture.isEmpty) picture = _text(item, 'ht:image');

      results.add(TrendingItem(
        title:   title,
        traffic: _normaliseTraffic(traffic),
        newsUrl: newsUrl,
        picture: picture,
      ));

      if (results.length >= maxItems.clamp(1, 20)) break;
    }

    return results;
  }

  // Safely reads the inner text of the first matching descendant element.
  static String _text(XmlElement element, String tag) {
    try {
      final found = element.findAllElements(tag);
      if (found.isEmpty) return '';
      return found.first.innerText.trim();
    } catch (_) {
      return '';
    }
  }

  // Converts raw traffic strings like "500,000+" → "500K+", "1,200,000+" → "1.2M+".
  static String _normaliseTraffic(String raw) {
    if (raw.isEmpty) return '';
    final digits = raw.replaceAll(',', '').replaceAll('+', '').trim();
    final n = int.tryParse(digits);
    if (n == null) return raw;
    if (n >= 1000000) {
      final m = n / 1000000;
      return '${m % 1 == 0 ? m.toInt() : m.toStringAsFixed(1)}M+';
    }
    if (n >= 1000) {
      final k = n / 1000;
      return '${k % 1 == 0 ? k.toInt() : k.toStringAsFixed(0)}K+';
    }
    return '$n+';
  }

  static List<TrendingItem> _fallback() => const [
    TrendingItem(title: 'What is artificial intelligence?', traffic: '', newsUrl: '', picture: ''),
    TrendingItem(title: 'How does cryptocurrency work?',    traffic: '', newsUrl: '', picture: ''),
    TrendingItem(title: 'Latest tech news today',           traffic: '', newsUrl: '', picture: ''),
    TrendingItem(title: 'How to learn coding?',             traffic: '', newsUrl: '', picture: ''),
    TrendingItem(title: 'Best programming languages 2025',  traffic: '', newsUrl: '', picture: ''),
    TrendingItem(title: 'Climate change effects',           traffic: '', newsUrl: '', picture: ''),
    TrendingItem(title: 'Space exploration updates',        traffic: '', newsUrl: '', picture: ''),
    TrendingItem(title: 'Health tips for students',         traffic: '', newsUrl: '', picture: ''),
  ];
}