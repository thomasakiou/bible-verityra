import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const String _defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://vmi2848672.contaboserver.net/bible',
  );

  String baseUrl = _defaultBaseUrl;
  String? _token;
  Map<String, dynamic>? currentUser;
  double localPoints = 0;
  int localStreak = 1;
  int localVersesLearned = 0;

  bool get isAuthenticated => _token != null && _token!.isNotEmpty;

  double get totalPoints => ((currentUser?['points'] as num?)?.toDouble()) ?? localPoints;
  int get streakDays {
    final remote = (currentUser?['streak_days'] as int?) ?? 1;
    return remote > localStreak ? remote : localStreak;
  }
  int get versesLearned {
    final remote = (currentUser?['verses_learned'] as int?) ?? 0;
    return remote > localVersesLearned ? remote : localVersesLearned;
  }

  String get formattedPoints {
    final pts = totalPoints;
    return pts == pts.roundToDouble() ? pts.toInt().toString() : pts.toStringAsFixed(1);
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token');
    localPoints = prefs.getDouble('local_points') ?? (prefs.getInt('local_points')?.toDouble() ?? 0);
    localStreak = prefs.getInt('local_streak') ?? 1;
    localVersesLearned = prefs.getInt('local_verses_learned') ?? 0;

    // Update daily streak locally based on calendar date
    final now = DateTime.now();
    final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final yesterday = now.subtract(const Duration(days: 1));
    final yesterdayStr =
        '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';
    final lastDate = prefs.getString('local_last_active_date');
    if (lastDate != todayStr) {
      if (lastDate == yesterdayStr) {
        localStreak += 1;
      } else if (lastDate != null) {
        localStreak = 1;
      }
      await prefs.setInt('local_streak', localStreak);
      await prefs.setString('local_last_active_date', todayStr);
    }

    final userJson = prefs.getString('auth_user');
    if (userJson != null) {
      currentUser = jsonDecode(userJson) as Map<String, dynamic>;
    }
  }

  Future<void> recordVersesLearned(int count) async {
    if (count <= 0) return;
    localVersesLearned += count;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('local_verses_learned', localVersesLearned);
    if (currentUser != null) {
      currentUser!['verses_learned'] = ((currentUser!['verses_learned'] as int?) ?? 0) + count;
      await prefs.setString('auth_user', jsonEncode(currentUser));
    }
    if (isAuthenticated) {
      try {
        final res = await _post('/api/v1/profile/verses-learned', {'count': count});
        final serverCount = res['verses_learned'] as int?;
        if (serverCount != null && currentUser != null) {
          currentUser!['verses_learned'] = serverCount;
          if (serverCount > localVersesLearned) {
            localVersesLearned = serverCount;
            await prefs.setInt('local_verses_learned', localVersesLearned);
          }
          await prefs.setString('auth_user', jsonEncode(currentUser));
        }
      } catch (_) {}
    }
  }

  Future<void> recordChapterRead(int bookNumber, int chapter, int verseCount) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${bookNumber}_$chapter';
    final seen = Set<String>.from(prefs.getStringList('read_chapters_set') ?? []);
    if (!seen.contains(key)) {
      seen.add(key);
      await prefs.setStringList('read_chapters_set', seen.toList());
      await recordVersesLearned(verseCount);
    }
  }

  Future<void> addLocalPoints(double delta) async {
    localPoints += delta;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('local_points', localPoints);
    if (currentUser != null) {
      currentUser!['points'] = (((currentUser!['points'] as num?)?.toDouble()) ?? 0) + delta;
      await prefs.setString('auth_user', jsonEncode(currentUser));
    }
  }

  Future<void> refreshMe() async {
    if (!isAuthenticated) return;
    try {
      final data = await _get('/api/v1/auth/me');
      final user = data['user'] as Map<String, dynamic>;
      currentUser = user;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('auth_user', jsonEncode(user));
    } catch (_) {}
  }

  Future<void> setBaseUrl(String url) async {
    baseUrl = url.trim().replaceAll(RegExp(r'/$'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('api_base_url', baseUrl);
  }

  Future<void> _saveAuth(String token, Map<String, dynamic> user) async {
    _token = token;
    currentUser = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
    await prefs.setString('auth_user', jsonEncode(user));
  }

  Future<void> logout() async {
    _token = null;
    currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('auth_user');
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  Future<Map<String, dynamic>> _get(String path, {Duration timeout = const Duration(seconds: 6)}) async {
    final resp = await http
        .get(Uri.parse('$baseUrl$path'), headers: _headers)
        .timeout(timeout);
    if (resp.statusCode >= 400) {
      throw Exception(_extractError(resp));
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final resp = await http.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
      body: jsonEncode(body),
    );
    if (resp.statusCode >= 400) {
      throw Exception(_extractError(resp));
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _patch(String path, Map<String, dynamic> body) async {
    final resp = await http.patch(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
      body: jsonEncode(body),
    );
    if (resp.statusCode >= 400) {
      throw Exception(_extractError(resp));
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  String _extractError(http.Response resp) {
    try {
      final data = jsonDecode(resp.body);
      return data['detail']?.toString() ?? 'Request failed (${resp.statusCode})';
    } catch (_) {
      return 'Request failed (${resp.statusCode})';
    }
  }

  Future<List<String>> getDownloadedVersions() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('downloaded_versions') ?? [];
  }

  Future<void> downloadVersionForOffline(String versionCode) async {
    final code = versionCode.toLowerCase();
    final data = await _get('/api/v1/bible/download/$code', timeout: const Duration(seconds: 90));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('offline_bible_bundle_$code', jsonEncode(data));

    final downloaded = Set<String>.from(prefs.getStringList('downloaded_versions') ?? []);
    downloaded.add(code);
    await prefs.setStringList('downloaded_versions', downloaded.toList());
  }

  Future<void> removeDownloadedVersion(String versionCode) async {
    final code = versionCode.toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('offline_bible_bundle_$code');
    final downloaded = Set<String>.from(prefs.getStringList('downloaded_versions') ?? []);
    downloaded.remove(code);
    await prefs.setStringList('downloaded_versions', downloaded.toList());
  }

  Future<Map<String, dynamic>> _getCachedOrFetch(
    String cacheKey,
    Future<Map<String, dynamic>> Function() fetcher, {
    bool cacheFirst = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(cacheKey);

    if (cacheFirst && cached != null) {
      // Return cached data immediately for instant UI load, then refresh in background if online
      unawaited(() async {
        try {
          final fresh = await fetcher();
          await prefs.setString(cacheKey, jsonEncode(fresh));
        } catch (_) {}
      }());
      return jsonDecode(cached) as Map<String, dynamic>;
    }

    try {
      final data = await fetcher();
      await prefs.setString(cacheKey, jsonEncode(data));
      return data;
    } catch (e) {
      if (cached != null) {
        return jsonDecode(cached) as Map<String, dynamic>;
      }
      rethrow;
    }
  }

  // Bible endpoints (with automatic offline caching)
  Future<List<dynamic>> getVersions() async {
    final data = await _getCachedOrFetch('cache_versions', () => _get('/api/v1/bible/versions'));
    return data['versions'] as List<dynamic>;
  }

  Future<List<dynamic>> getBooks(String versionCode) async {
    final code = versionCode.toLowerCase();
    final data = await _getCachedOrFetch('cache_books_wrap_$code', () => _get('/api/v1/bible/books?version_code=$code'));
    return data['books'] as List<dynamic>;
  }

  Future<Map<String, dynamic>> getChapter(String versionCode, int bookNumber, int chapter) async {
    final code = versionCode.toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final bundleRaw = prefs.getString('offline_bible_bundle_$code');
    if (bundleRaw != null) {
      final bundle = jsonDecode(bundleRaw) as Map<String, dynamic>;
      final chapters = bundle['chapters'] as Map<String, dynamic>;
      final verses = chapters['$bookNumber:$chapter'];
      if (verses != null) {
        final books = bundle['books'] as List<dynamic>;
        final versionInfo = bundle['version'] as Map<String, dynamic>;
        final bInfo = books.cast<Map<String, dynamic>>().firstWhere(
              (b) => b['book_number'] == bookNumber,
              orElse: () => {'localized_name': 'Book $bookNumber', 'canonical_name': 'Book $bookNumber', 'chapter_count': 1},
            );
        return {
          'version_code': code,
          'version_name': versionInfo['name'],
          'book_number': bookNumber,
          'book_name': bInfo['localized_name'],
          'canonical_name': bInfo['canonical_name'],
          'chapter': chapter,
          'total_chapters': bInfo['chapter_count'],
          'verses': verses,
        };
      }
    }
    return _getCachedOrFetch(
      'cache_ch_${code}_${bookNumber}_$chapter',
      () => _get('/api/v1/bible/chapters/$versionCode/$bookNumber/$chapter'),
    );
  }

  Future<Map<String, dynamic>> compareVerse(int bookNumber, int chapter, int verse) =>
      _get('/api/v1/bible/compare/$bookNumber/$chapter/$verse');

  Future<Map<String, dynamic>> searchVerses(String query, String versionCode) =>
      _get('/api/v1/bible/search?q=${Uri.encodeQueryComponent(query)}&version_code=$versionCode');

  Future<Map<String, dynamic>> getDailyVerse(String versionCode) {
    final today = DateTime.now();
    final dayKey = '${today.year}-${today.month}-${today.day}_$versionCode';
    return _getCachedOrFetch('cache_daily_$dayKey', () => _get('/api/v1/bible/daily-verse?version_code=$versionCode'));
  }

  Future<Map<String, dynamic>> getPrayerMoment({
    required String slot,
    required DateTime localNow,
    required String versionCode,
  }) =>
      _getCachedOrFetch(
        'cache_prayer_${localNow.month}_${localNow.day}_${slot}_$versionCode',
        () => _get(
          '/api/v1/bible/prayer-moment?slot=$slot&month=${localNow.month}&day=${localNow.day}&weekday=${localNow.weekday}&version_code=$versionCode',
        ),
      );

  // AI endpoints
  Future<Map<String, dynamic>> explainVerse(int bookNumber, int chapter, int verse, String versionCode) =>
      _post('/api/v1/ai/explain', {
        'book_number': bookNumber,
        'chapter': chapter,
        'verse': verse,
        'version_code': versionCode,
      });

  Future<Map<String, dynamic>> askBible(String question, String versionCode) =>
      _post('/api/v1/ai/ask', {
        'question': question,
        'version_code': versionCode,
      });

  // Auth
  Future<Map<String, dynamic>> register(String email, String displayName, String password) async {
    final data = await _post('/api/v1/auth/register', {
      'email': email,
      'display_name': displayName,
      'password': password,
    });
    await _saveAuth(data['token'] as String, data['user'] as Map<String, dynamic>);
    return data['user'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    final data = await _post('/api/v1/auth/login', {
      'email': email,
      'password': password,
    });
    await _saveAuth(data['token'] as String, data['user'] as Map<String, dynamic>);
    return data['user'] as Map<String, dynamic>;
  }

  // Bookmarks & Notes
  Future<List<dynamic>> getBookmarks() async =>
      (await _get('/api/v1/bookmarks'))['bookmarks'] as List<dynamic>;

  Future<void> saveBookmark(String versionCode, int bookNumber, int chapter, int verse, String? highlightColor) =>
      _post('/api/v1/bookmarks', {
        'version_code': versionCode,
        'book_number': bookNumber,
        'chapter': chapter,
        'verse': verse,
        'highlight_color': highlightColor,
      });

  Future<List<dynamic>> getNotes() async =>
      (await _get('/api/v1/notes'))['notes'] as List<dynamic>;

  Future<void> createNote(String versionCode, int bookNumber, int chapter, int verse, String title, String content) =>
      _post('/api/v1/notes', {
        'version_code': versionCode,
        'book_number': bookNumber,
        'chapter': chapter,
        'verse': verse,
        'title': title,
        'content': content,
      });

  // Reading Plans (offline-cached)
  Future<List<dynamic>> getReadingPlans() async =>
      (await _getCachedOrFetch('cache_reading_plans', () => _get('/api/v1/reading-plans')))['plans'] as List<dynamic>;

  Future<Map<String, dynamic>> getReadingPlanDetail(int planId) =>
      _getCachedOrFetch('cache_plan_$planId', () => _get('/api/v1/reading-plans/$planId'));

  Future<List<dynamic>> togglePlanDay(int planId, int dayNumber) async =>
      (await _post('/api/v1/reading-plans/$planId/days/$dayNumber/toggle', {}))['completed_days'] as List<dynamic>;

  // Quizzes
  Future<Map<String, dynamic>> getQuizPack({String? category, int limit = 10}) async {
    final catParam = category != null && category != 'All' ? '&category=$category' : '';
    return _get('/api/v1/quizzes?limit=$limit$catParam');
  }

  Future<List<dynamic>> getQuizQuestions({String? category, int limit = 10}) async =>
      (await getQuizPack(category: category, limit: limit))['questions'] as List<dynamic>;

  Future<Map<String, dynamic>> submitQuiz(
    String category,
    int score,
    int total, {
    bool isTimed = false,
    int easyCorrect = 0,
    int mediumCorrect = 0,
    int hardCorrect = 0,
  }) =>
      _post('/api/v1/quizzes/submit', {
        'category': category,
        'score': score,
        'total_questions': total,
        'is_timed': isTimed,
        'easy_correct': easyCorrect,
        'medium_correct': mediumCorrect,
        'hard_correct': hardCorrect,
      });

  Future<Map<String, dynamic>> getProgression() =>
      _getCachedOrFetch('cache_progression', () => _get('/api/v1/profile/progression'), cacheFirst: false);

  Future<Map<String, dynamic>> updateChurch(String churchName) =>
      _post('/api/v1/auth/church', {'church_name': churchName});

  Future<Map<String, dynamic>> getLeaderboard(String scope) =>
      _getCachedOrFetch('cache_leaderboard_$scope', () => _get('/api/v1/leaderboard?scope=$scope'), cacheFirst: false);

  Future<Map<String, dynamic>> createMultiplayerMatch(String category) =>
      _post('/api/v1/multiplayer/create', {'category': category});

  Future<List<dynamic>> getOpenMatches() async =>
      (await _get('/api/v1/multiplayer/open'))['matches'] as List<dynamic>;

  Future<Map<String, dynamic>> joinMultiplayerMatch(String matchCode) =>
      _post('/api/v1/multiplayer/${matchCode.trim().toUpperCase()}/join', {});

  Future<Map<String, dynamic>> submitMultiplayerScore(String matchCode, int score) =>
      _post('/api/v1/multiplayer/${matchCode.trim().toUpperCase()}/submit', {'score': score});

  Future<void> deleteMultiplayerMatch(String matchCode) async {
    final resp = await http.delete(
      Uri.parse('$baseUrl/api/v1/multiplayer/${matchCode.trim().toUpperCase()}'),
      headers: _headers,
    );
    if (resp.statusCode >= 400) {
      throw Exception(_extractError(resp));
    }
  }

  // Prayers
  Future<List<dynamic>> getPrayers() async =>
      (await _get('/api/v1/prayers'))['prayers'] as List<dynamic>;

  Future<void> createPrayer(String title, String details) =>
      _post('/api/v1/prayers', {'title': title, 'details': details, 'status': 'ongoing'});

  Future<void> updatePrayerStatus(int id, String status, {String? testimony}) =>
      _patch('/api/v1/prayers/$id', {'status': status, 'testimony': ?testimony});

  // Spiritual Journal
  Future<List<dynamic>> getJournalEntries({String? entryType}) async {
    final param = entryType != null && entryType != 'all' ? '?entry_type=$entryType' : '';
    return (await _get('/api/v1/journal$param'))['entries'] as List<dynamic>;
  }

  Future<void> createJournalEntry(String entryType, String title, String content) =>
      _post('/api/v1/journal', {'entry_type': entryType, 'title': title, 'content': content});

  // Bible Academy (Characters, Timeline, Geography, Family Mode — offline-cached)
  Future<List<dynamic>> getCharacters() async =>
      (await _getCachedOrFetch('cache_characters', () => _get('/api/v1/academy/characters')))['characters'] as List<dynamic>;

  Future<Map<String, dynamic>> getCharacterDetail(String slug) =>
      _getCachedOrFetch('cache_char_$slug', () => _get('/api/v1/academy/characters/$slug'));

  Future<List<dynamic>> getTimeline() async =>
      (await _getCachedOrFetch('cache_timeline', () => _get('/api/v1/academy/timeline')))['events'] as List<dynamic>;

  // Scripture Connections
  Future<Map<String, dynamic>> getScriptureConnections(int bookNumber, int chapter, int verse, String versionCode) =>
      _get('/api/v1/bible/connections/$bookNumber/$chapter/$verse?version_code=$versionCode');

  // Sermon Builder
  Future<Map<String, dynamic>> buildSermonOutline(String topic, String versionCode) =>
      _post('/api/v1/ai/sermon-builder', {'topic': topic, 'version_code': versionCode});

  // Bible Geography Explorer (offline-cached)
  Future<List<dynamic>> getGeography() async =>
      (await _getCachedOrFetch('cache_geography', () => _get('/api/v1/academy/geography')))['locations'] as List<dynamic>;

  // Family Bible Mode (offline-cached)
  Future<List<dynamic>> getFamilyLessons() async =>
      (await _getCachedOrFetch('cache_family_lessons', () => _get('/api/v1/academy/family-lessons')))['lessons'] as List<dynamic>;

  Future<void> createFamilyLesson({
    required String title,
    required String ageGroup,
    required String scriptureReference,
    required String storySummary,
    required String familyActivity,
    required String quizQuestion,
    required String quizAnswer,
  }) =>
      _post('/api/v1/academy/family-lessons', {
        'title': title,
        'age_group': ageGroup,
        'scripture_reference': scriptureReference,
        'story_summary': storySummary,
        'family_activity': familyActivity,
        'quiz_question': quizQuestion,
        'quiz_answer': quizAnswer,
      });

  // Christian Community & Fellowship (offline fallback)
  Future<List<dynamic>> getCommunityGroups() async =>
      (await _getCachedOrFetch('cache_comm_groups', () => _get('/api/v1/community/groups'), cacheFirst: false))['groups'] as List<dynamic>;

  Future<void> createCommunityGroup(String name, String groupType, String description) =>
      _post('/api/v1/community/groups', {'name': name, 'group_type': groupType, 'description': description});

  Future<void> joinCommunityGroup(int groupId) =>
      _post('/api/v1/community/groups/$groupId/join', {});

  Future<List<dynamic>> getCommunityPosts({String? postType}) async {
    final param = postType != null && postType != 'all' ? '?post_type=$postType' : '';
    final key = 'cache_comm_posts_${postType ?? 'all'}';
    return (await _getCachedOrFetch(key, () => _get('/api/v1/community/posts$param'), cacheFirst: false))['posts'] as List<dynamic>;
  }

  Future<void> createCommunityPost({
    int? groupId,
    required String postType,
    String? scriptureReference,
    required String title,
    required String content,
  }) =>
      _post('/api/v1/community/posts', {
        'group_id': ?groupId,
        'post_type': postType,
        'scripture_reference': ?scriptureReference,
        'title': title,
        'content': content,
      });

  Future<List<dynamic>> getPostComments(int postId) async =>
      (await _get('/api/v1/community/posts/$postId/comments'))['comments'] as List<dynamic>;

  Future<void> addPostComment(int postId, String content) =>
      _post('/api/v1/community/posts/$postId/comments', {'content': content});

  Future<void> reportPost(int postId, String reason) =>
      _post('/api/v1/community/posts/$postId/report', {'reason': reason});

  Future<List<dynamic>> getStudySessions() async =>
      (await _getCachedOrFetch('cache_comm_sessions', () => _get('/api/v1/community/sessions'), cacheFirst: false))['sessions'] as List<dynamic>;

  Future<void> createStudySession({
    required String title,
    String? scriptureReference,
    required String scheduledAt,
    String? meetingLink,
  }) =>
      _post('/api/v1/community/sessions', {
        'title': title,
        'scripture_reference': ?scriptureReference,
        'scheduled_at': scheduledAt,
        'meeting_link': ?meetingLink,
      });
}
