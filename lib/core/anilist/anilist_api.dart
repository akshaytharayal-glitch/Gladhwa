import 'package:dio/dio.dart';

/// A series as described by AniList (high-resolution posters, community
/// scores, popularity and release status).
class AniMedia {
  const AniMedia({
    required this.id,
    required this.title,
    this.romaji,
    this.native,
    this.synonyms = const [],
    this.cover,
    this.coverColor,
    this.banner,
    this.description,
    this.averageScore,
    this.popularity = 0,
    this.favourites = 0,
    this.trending = 0,
    this.genres = const [],
    this.status,
    this.startYear,
    this.startMonth,
    this.startDay,
    this.chapters,
    this.country,
    this.format,
    this.siteUrl,
  });

  final int id;
  final String title;
  final String? romaji;
  final String? native;
  final List<String> synonyms;

  /// Largest poster AniList has (usually ~460x650).
  final String? cover;

  /// Average colour of the poster as `#rrggbb`.
  final String? coverColor;
  final String? banner;
  final String? description;

  /// 0-100 community score, or null when there are too few votes.
  final int? averageScore;
  final int popularity;
  final int favourites;
  final int trending;
  final List<String> genres;
  final String? status;
  final int? startYear;
  final int? startMonth;
  final int? startDay;
  final int? chapters;
  final String? country;
  final String? format;
  final String? siteUrl;

  /// Score out of 10 with one decimal, e.g. 8.4.
  double? get score10 =>
      averageScore == null || averageScore == 0 ? null : averageScore! / 10;

  bool get isUpcoming => status == 'NOT_YET_RELEASED';

  String get statusLabel {
    switch (status) {
      case 'RELEASING':
        return 'Ongoing';
      case 'FINISHED':
        return 'Completed';
      case 'NOT_YET_RELEASED':
        return 'Upcoming';
      case 'CANCELLED':
        return 'Cancelled';
      case 'HIATUS':
        return 'On hiatus';
      default:
        return 'Unknown';
    }
  }

  /// Best-effort release date. Partial dates resolve to the earliest day.
  DateTime? get startDate {
    if (startYear == null) return null;
    return DateTime(startYear!, startMonth ?? 1, startDay ?? 1);
  }

  /// Human readable release text, e.g. "Mar 2027" or "2027".
  String? get releaseLabel {
    if (startYear == null) return null;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    if (startMonth == null) return '$startYear';
    final m = months[(startMonth! - 1).clamp(0, 11)];
    if (startDay == null) return '$m $startYear';
    return '$startDay $m $startYear';
  }

  List<String> get allTitles => [
        title,
        if (romaji != null) romaji!,
        if (native != null) native!,
        ...synonyms,
      ];

  static AniMedia fromJson(Map<String, dynamic> j) {
    final title = (j['title'] as Map?) ?? const {};
    final cover = (j['coverImage'] as Map?) ?? const {};
    final start = (j['startDate'] as Map?) ?? const {};
    String? s(dynamic v) {
      final t = v?.toString().trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    final romaji = s(title['romaji']);
    final english = s(title['english']);
    return AniMedia(
      id: (j['id'] as num).toInt(),
      title: english ?? romaji ?? s(title['native']) ?? 'Untitled',
      romaji: romaji,
      native: s(title['native']),
      synonyms: [
        for (final x in (j['synonyms'] as List? ?? const []))
          if (s(x) != null) s(x)!,
      ],
      cover: s(cover['extraLarge']) ?? s(cover['large']),
      coverColor: s(cover['color']),
      banner: s(j['bannerImage']),
      description: _cleanDescription(s(j['description'])),
      averageScore: (j['averageScore'] as num?)?.toInt(),
      popularity: (j['popularity'] as num?)?.toInt() ?? 0,
      favourites: (j['favourites'] as num?)?.toInt() ?? 0,
      trending: (j['trending'] as num?)?.toInt() ?? 0,
      genres: [
        for (final g in (j['genres'] as List? ?? const []))
          if (s(g) != null) s(g)!,
      ],
      status: s(j['status']),
      startYear: (start['year'] as num?)?.toInt(),
      startMonth: (start['month'] as num?)?.toInt(),
      startDay: (start['day'] as num?)?.toInt(),
      chapters: (j['chapters'] as num?)?.toInt(),
      country: s(j['countryOfOrigin']),
      format: s(j['format']),
      siteUrl: s(j['siteUrl']),
    );
  }

  static String? _cleanDescription(String? raw) {
    if (raw == null) return null;
    var t = raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
    t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    return t.isEmpty ? null : t;
  }
}

/// Ranked lists AniList can produce.
enum AniSort {
  trending('TRENDING_DESC'),
  popular('POPULARITY_DESC'),
  score('SCORE_DESC'),
  newest('START_DATE_DESC'),
  search('SEARCH_MATCH');

  const AniSort(this.value);
  final String value;
}

/// Minimal AniList GraphQL client (https://docs.anilist.co). No API key is
/// needed for public reads. Results are cached in memory for a short time to
/// stay well inside AniList's rate limit.
class AniListApi {
  AniListApi({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://graphql.anilist.co',
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 20),
              headers: const {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
            ));

  final Dio _dio;

  static const Duration _ttl = Duration(minutes: 20);
  final Map<String, ({DateTime at, List<AniMedia> data})> _cache = {};
  final Map<String, AniMedia?> _matchCache = {};

  static const String _fields = '''
    id
    title { romaji english native }
    synonyms
    coverImage { extraLarge large color }
    bannerImage
    description(asHtml: false)
    averageScore
    popularity
    favourites
    trending
    genres
    status
    startDate { year month day }
    chapters
    countryOfOrigin
    format
    siteUrl
  ''';

  static const String _pageQuery = '''
    query (\$page: Int, \$perPage: Int, \$sort: [MediaSort], \$country: CountryCode,
           \$status: MediaStatus, \$search: String, \$minPopularity: Int) {
      Page(page: \$page, perPage: \$perPage) {
        media(
          type: MANGA
          isAdult: false
          countryOfOrigin: \$country
          status: \$status
          search: \$search
          sort: \$sort
          popularity_greater: \$minPopularity
          format_not_in: [NOVEL]
        ) { $_fields }
      }
    }
  ''';

  static const String _byIdQuery = '''
    query (\$id: Int) {
      Media(id: \$id, type: MANGA) { $_fields }
    }
  ''';

  Future<Map<String, dynamic>> _post(
    String query,
    Map<String, dynamic> variables,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '',
      data: {'query': query, 'variables': variables},
    );
    final body = response.data ?? const {};
    if (body['errors'] != null && body['data'] == null) {
      throw Exception('AniList error: ${body['errors']}');
    }
    return (body['data'] as Map<String, dynamic>?) ?? const {};
  }

  /// A ranked page of series.
  ///
  /// [country] is an ISO code: `KR` manhwa, `CN` manhua, `JP` manga.
  Future<List<AniMedia>> fetchList({
    AniSort sort = AniSort.trending,
    String? country = 'KR',
    String? status,
    String? search,
    int minPopularity = 0,
    int page = 1,
    int perPage = 20,
  }) async {
    final key = '$sort|$country|$status|$search|$minPopularity|$page|$perPage';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.at) < _ttl) {
      return hit.data;
    }
    final vars = <String, dynamic>{
      'page': page,
      'perPage': perPage,
      'sort': [sort.value],
      if (country != null) 'country': country,
      if (status != null) 'status': status,
      if (search != null && search.isNotEmpty) 'search': search,
      if (minPopularity > 0) 'minPopularity': minPopularity,
    };
    final data = await _post(_pageQuery, vars);
    final media = ((data['Page'] as Map?)?['media'] as List?) ?? const [];
    final list = [
      for (final m in media)
        if (m is Map<String, dynamic>) AniMedia.fromJson(m),
    ];
    _cache[key] = (at: DateTime.now(), data: list);
    return list;
  }

  Future<List<AniMedia>> search(String query, {String? country}) {
    return fetchList(
      sort: AniSort.search,
      country: country,
      search: query,
      perPage: 24,
    );
  }

  Future<AniMedia?> byId(int id) async {
    final data = await _post(_byIdQuery, {'id': id});
    final m = data['Media'];
    return m is Map<String, dynamic> ? AniMedia.fromJson(m) : null;
  }

  /// Finds the AniList entry that best matches a source's series title, so
  /// the app can show a crisp poster and an accurate community score.
  Future<AniMedia?> matchTitle(String title) async {
    final key = _norm(title);
    if (key.isEmpty) return null;
    if (_matchCache.containsKey(key)) return _matchCache[key];
    AniMedia? best;
    try {
      final results = await fetchList(
        sort: AniSort.search,
        country: null,
        search: title,
        perPage: 6,
      );
      var bestScore = 0.0;
      for (final m in results) {
        final s = _similarity(key, m.allTitles);
        if (s > bestScore) {
          bestScore = s;
          best = m;
        }
      }
      if (bestScore < 0.82) best = null;
    } catch (_) {
      return null; // don't cache failures
    }
    _matchCache[key] = best;
    return best;
  }

  /// 0..1 similarity between a source's series title and AniList titles.
  static double titleMatch(String sourceTitle, List<String> titles) =>
      _similarity(_norm(sourceTitle), titles);

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9À-￿]+'), ' ').trim();

  static double _similarity(String normalizedQuery, List<String> titles) {
    var best = 0.0;
    for (final t in titles) {
      final n = _norm(t);
      if (n.isEmpty) continue;
      if (n == normalizedQuery) return 1;
      final shorter = n.length < normalizedQuery.length ? n : normalizedQuery;
      final longer = n.length < normalizedQuery.length ? normalizedQuery : n;
      if (shorter.length >= 5 && longer.contains(shorter)) {
        final ratio = shorter.length / longer.length;
        if (ratio > best) best = ratio;
      }
    }
    return best;
  }
}
