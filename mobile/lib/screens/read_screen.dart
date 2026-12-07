import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:share_plus/share_plus.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/verityra_loading.dart';

class ReadScreen extends StatefulWidget {
  final ApiService api;
  final String activeVersion;
  final int bookNumber;
  final int chapter;
  final void Function(String versionCode) onVersionChanged;
  final void Function(int bookNumber, int chapter) onLocationChanged;

  const ReadScreen({
    super.key,
    required this.api,
    required this.activeVersion,
    required this.bookNumber,
    required this.chapter,
    required this.onVersionChanged,
    required this.onLocationChanged,
  });

  @override
  State<ReadScreen> createState() => _ReadScreenState();
}

class _ReadScreenState extends State<ReadScreen> {
  Map<String, dynamic>? _chapterData;
  List<dynamic> _versions = [];
  List<dynamic> _books = [];
  Set<String> _downloadedVersions = {};
  String? _downloadingCode;
  bool _loading = true;
  String? _error;

  // Audio Bible (TTS + real-time word-by-word highlighting)
  final FlutterTts _tts = FlutterTts();
  bool _isSpeaking = false;
  String _voiceGender = 'woman'; // 'man' or 'woman'
  int? _speakingVerseIdx;
  int _wordStart = -1;
  int _wordEnd = -1;
  int _speechSessionId = 0;
  Timer? _wordSyncTimer;
  DateTime? _verseStartTime;
  String _activeSpeechText = '';
  int _verseCharCount = 0;
  double _charsPerSecond = 16.0; // Auto-calibrates after each verse

  @override
  void initState() {
    super.initState();
    _initTts();
    _loadInitial();
  }

  void _initTts() {
    _tts.setSpeechRate(0.48);
    _applyVoiceGender(_voiceGender);
    _tts.setStartHandler(() {
      if (!mounted || !_isSpeaking || _activeSpeechText.isEmpty) return;
      _verseStartTime = DateTime.now();
      _startWordSyncSchedule(_activeSpeechText, _speechSessionId);
    });
    _tts.setCompletionHandler(() {
      _wordSyncTimer?.cancel();
      if (!mounted || !_isSpeaking) return;
      // Self-calibrate reading speed from actual verse playback duration
      if (_verseStartTime != null && _verseCharCount > 10) {
        final elapsedSec = DateTime.now().difference(_verseStartTime!).inMilliseconds / 1000.0;
        if (elapsedSec > 0.6) {
          final measured = (_verseCharCount / elapsedSec).clamp(8.0, 24.0);
          _charsPerSecond = (_charsPerSecond * 0.4) + (measured * 0.6);
        }
      }
      final verses = (_chapterData?['verses'] as List<dynamic>?) ?? [];
      final nextIdx = (_speakingVerseIdx ?? -1) + 1;
      if (nextIdx < verses.length) {
        _speakVerseAt(nextIdx);
      } else {
        _stopAudio();
      }
    });
    _tts.setErrorHandler((_) {
      _wordSyncTimer?.cancel();
      if (mounted) _stopAudio();
    });
  }

  void _startWordSyncSchedule(String text, int session) {
    _wordSyncTimer?.cancel();
    final matches = RegExp(r'\S+').allMatches(text).toList();
    if (matches.isEmpty) return;

    int idx = 0;
    void scheduleNext() {
      if (!mounted || !_isSpeaking || session != _speechSessionId || idx >= matches.length) return;
      final m = matches[idx];
      setState(() {
        _wordStart = m.start;
        _wordEnd = m.end;
      });
      final wordText = text.substring(m.start, m.end);
      // Duration proportional to word length + light punctuation pause
      var ms = ((wordText.length + 1) / _charsPerSecond * 1000).round().clamp(85, 900);
      if (wordText.endsWith(',') || wordText.endsWith(';') || wordText.endsWith(':')) {
        ms += 80;
      } else if (wordText.endsWith('.') || wordText.endsWith('!') || wordText.endsWith('?')) {
        ms += 130;
      }
      idx++;
      _wordSyncTimer = Timer(Duration(milliseconds: ms), scheduleNext);
    }

    scheduleNext();
  }

  Future<void> _applyVoiceGender(String gender) async {
    _voiceGender = gender;
    try {
      final rawVoices = await _tts.getVoices;
      if (rawVoices is List) {
        final target = gender == 'man' ? 'male' : 'female';
        for (final v in rawVoices) {
          if (v is Map) {
            final name = (v['name'] ?? '').toString().toLowerCase();
            final locale = (v['locale'] ?? '').toString().toLowerCase();
            final vGender = (v['gender'] ?? '').toString().toLowerCase();
            final isEn = locale.startsWith('en');
            final matchesGender = vGender == target ||
                (gender == 'man' && (name.contains('male') && !name.contains('female') || name.contains('-iom-') || name.contains('-tpd-'))) ||
                (gender == 'woman' && (name.contains('female') || name.contains('-sfg-') || name.contains('-iob-')));
            if (isEn && matchesGender && v['name'] != null && v['locale'] != null) {
              await _tts.setVoice({'name': v['name'].toString(), 'locale': v['locale'].toString()});
              break;
            }
          }
        }
      }
      // Pitch ensures a distinct Man vs Woman voice even when device has a single offline TTS voice
      await _tts.setPitch(gender == 'man' ? 0.80 : 1.16);
    } catch (_) {}
  }

  Future<void> _speakVerseAt(int index) async {
    final verses = (_chapterData?['verses'] as List<dynamic>?) ?? [];
    if (index < 0 || index >= verses.length) {
      await _stopAudio();
      return;
    }
    final text = (verses[index] as Map<String, dynamic>)['clean_text'] as String;
    _wordSyncTimer?.cancel();
    _speechSessionId++;
    _activeSpeechText = text;
    _verseCharCount = text.length;
    _verseStartTime = null;
    setState(() {
      _isSpeaking = true;
      _speakingVerseIdx = index;
      _wordStart = -1;
      _wordEnd = -1;
    });
    await _tts.speak(text);
  }

  Future<void> _stopAudio() async {
    _speechSessionId++;
    _wordSyncTimer?.cancel();
    await _tts.stop();
    if (mounted) {
      setState(() {
        _isSpeaking = false;
        _speakingVerseIdx = null;
        _wordStart = -1;
        _wordEnd = -1;
      });
    }
  }

  @override
  void dispose() {
    _wordSyncTimer?.cancel();
    _tts.stop();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ReadScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeVersion != widget.activeVersion ||
        oldWidget.bookNumber != widget.bookNumber ||
        oldWidget.chapter != widget.chapter) {
      _loadChapter();
      if (oldWidget.activeVersion != widget.activeVersion) {
        _loadBooks();
      }
    }
  }

  Future<void> _loadInitial() async {
    try {
      final downloaded = await widget.api.getDownloadedVersions();
      final results = await Future.wait([
        widget.api.getVersions(),
        widget.api.getBooks(widget.activeVersion),
        widget.api.getChapter(widget.activeVersion, widget.bookNumber, widget.chapter),
      ]);
      if (mounted) {
        final chData = results[2] as Map<String, dynamic>;
        setState(() {
          _downloadedVersions = downloaded.toSet();
          _versions = results[0] as List<dynamic>;
          _books = results[1] as List<dynamic>;
          _chapterData = chData;
          _loading = false;
        });
        final vCount = (chData['verses'] as List<dynamic>?)?.length ?? 0;
        if (vCount > 0) {
          widget.api.recordChapterRead(widget.bookNumber, widget.chapter, vCount);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadBooks() async {
    try {
      final books = await widget.api.getBooks(widget.activeVersion);
      if (mounted) setState(() => _books = books);
    } catch (_) {}
  }

  Future<void> _loadChapter() async {
    await _stopAudio();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.getChapter(widget.activeVersion, widget.bookNumber, widget.chapter);
      if (mounted) {
        setState(() => _chapterData = data);
        final vCount = (data['verses'] as List<dynamic>?)?.length ?? 0;
        if (vCount > 0) {
          widget.api.recordChapterRead(widget.bookNumber, widget.chapter, vCount);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openVersionPicker() {
    final filterCtrl = TextEditingController();
    String query = '';
    final sortedVersions = List<dynamic>.from(_versions)
      ..sort((a, b) => (a['name'] as String).toLowerCase().compareTo((b['name'] as String).toLowerCase()));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = query.isEmpty
              ? sortedVersions
              : sortedVersions.where((v) {
                  final name = (v['name'] ?? '').toString().toLowerCase();
                  final code = (v['code'] ?? '').toString().toLowerCase();
                  final lang = (v['language_name'] ?? '').toString().toLowerCase();
                  return name.contains(query) || code.contains(query) || lang.contains(query);
                }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.8,
            builder: (_, ctrl) => Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('Select or Download Bible Version', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    controller: filterCtrl,
                    decoration: InputDecoration(
                      hintText: 'Search version (e.g. NIV, Pidgin, Yoruba, ESV)...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                filterCtrl.clear();
                                setModalState(() => query = '');
                              },
                            )
                          : null,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      isDense: true,
                    ),
                    onChanged: (val) => setModalState(() => query = val.trim().toLowerCase()),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('No matching Bible versions found.'))
                      : ListView.builder(
                          controller: ctrl,
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final v = filtered[i];
                            final code = v['code'] as String;
                            final selected = code == widget.activeVersion;
                            final isDownloaded = _downloadedVersions.contains(code);
                            final isDownloading = _downloadingCode == code;
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: selected ? VerityraTheme.navy : Colors.grey.shade200,
                                foregroundColor: selected ? Colors.white : Colors.black87,
                                child: Text((v['language_code'] as String).toUpperCase(), style: const TextStyle(fontSize: 12)),
                              ),
                              title: Text(v['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text('${v['language_name']} • ${v['testament_scope']}${isDownloaded ? ' • Offline Ready' : ''}'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isDownloading)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: VerityraTheme.gold.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: VerityraTheme.gold)),
                                          SizedBox(width: 6),
                                          Text('Saving...', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: VerityraTheme.gold)),
                                        ],
                                      ),
                                    )
                                  else
                                    InkWell(
                                      borderRadius: BorderRadius.circular(20),
                                      onTap: () async {
                                        if (isDownloaded) {
                                          await widget.api.removeDownloadedVersion(code);
                                          final updated = await widget.api.getDownloadedVersions();
                                          setModalState(() => _downloadedVersions = updated.toSet());
                                          if (mounted) setState(() => _downloadedVersions = updated.toSet());
                                          return;
                                        }
                                        setModalState(() => _downloadingCode = code);
                                        setState(() => _downloadingCode = code);
                                        try {
                                          await widget.api.downloadVersionForOffline(code);
                                          final updated = await widget.api.getDownloadedVersions();
                                          setModalState(() => _downloadedVersions = updated.toSet());
                                          if (mounted) {
                                            setState(() => _downloadedVersions = updated.toSet());
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('${v['name']} downloaded for offline reading!')),
                                            );
                                          }
                                        } catch (e) {
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('Download failed: ${e.toString().replaceFirst('Exception: ', '')}')),
                                            );
                                          }
                                        } finally {
                                          setModalState(() => _downloadingCode = null);
                                          if (mounted) setState(() => _downloadingCode = null);
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isDownloaded
                                              ? Colors.green.withValues(alpha: 0.14)
                                              : VerityraTheme.navy.withValues(alpha: 0.08),
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(
                                            color: isDownloaded ? Colors.green.withValues(alpha: 0.45) : Colors.transparent,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isDownloaded ? Icons.offline_pin_rounded : Icons.cloud_download_rounded,
                                              size: 16,
                                              color: isDownloaded ? Colors.green.shade700 : VerityraTheme.navy,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              isDownloaded ? 'Offline' : 'Download',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: isDownloaded ? Colors.green.shade700 : VerityraTheme.navy,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  if (selected) ...[
                                    const SizedBox(width: 6),
                                    const Icon(Icons.check_circle, color: VerityraTheme.gold, size: 20),
                                  ],
                                ],
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                widget.onVersionChanged(code);
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openBookPicker() {
    final filterCtrl = TextEditingController();
    String query = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = query.isEmpty
              ? _books
              : _books.where((b) {
                  final loc = (b['localized_name'] ?? '').toString().toLowerCase();
                  final can = (b['canonical_name'] ?? '').toString().toLowerCase();
                  final abbr = (b['abbreviation'] ?? '').toString().toLowerCase();
                  return loc.contains(query) || can.contains(query) || abbr.contains(query);
                }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.8,
            builder: (_, ctrl) => Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('Select Book & Chapter', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    controller: filterCtrl,
                    decoration: InputDecoration(
                      hintText: 'Search book (e.g. Genesis, Psalms, John)...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                filterCtrl.clear();
                                setModalState(() => query = '');
                              },
                            )
                          : null,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      isDense: true,
                    ),
                    onChanged: (val) => setModalState(() => query = val.trim().toLowerCase()),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('No matching books found.'))
                      : ListView.builder(
                          controller: ctrl,
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final b = filtered[i];
                            final available = b['available_in_version'] == true;
                            final chCount = b['chapter_count'] as int;
                            return ExpansionTile(
                              enabled: available,
                              title: Text(
                                b['localized_name'] as String,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: available ? null : Colors.grey,
                                ),
                              ),
                              subtitle: Text('${b['testament']} • $chCount chapters'),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: List.generate(chCount, (cIdx) {
                                      final ch = cIdx + 1;
                                      return ActionChip(
                                        label: Text('$ch'),
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          widget.onLocationChanged(b['book_number'] as int, ch);
                                        },
                                      );
                                    }),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openSearchSheet() {
    final searchCtrl = TextEditingController();
    List<dynamic> results = [];
    bool searching = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: searchCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'Search words or phrases in ${widget.activeVersion.toUpperCase()}...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search),
                      onPressed: () async {
                        if (searchCtrl.text.trim().length < 2) return;
                        setModalState(() => searching = true);
                        try {
                          final res = await widget.api.searchVerses(searchCtrl.text.trim(), widget.activeVersion);
                          setModalState(() => results = res['results'] as List<dynamic>);
                        } finally {
                          setModalState(() => searching = false);
                        }
                      },
                    ),
                  ),
                  onSubmitted: (val) async {
                    if (val.trim().length < 2) return;
                    setModalState(() => searching = true);
                    try {
                      final res = await widget.api.searchVerses(val.trim(), widget.activeVersion);
                      setModalState(() => results = res['results'] as List<dynamic>);
                    } finally {
                      setModalState(() => searching = false);
                    }
                  },
                ),
                const SizedBox(height: 12),
                if (searching) const LinearProgressIndicator(),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: results.length,
                    itemBuilder: (_, i) {
                      final r = results[i];
                      return ListTile(
                        title: Text('${r['book_name']} ${r['chapter']}:${r['verse']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(r['clean_text'] as String, maxLines: 3, overflow: TextOverflow.ellipsis),
                        onTap: () {
                          Navigator.pop(ctx);
                          widget.onLocationChanged(r['book_number'] as int, r['chapter'] as int);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openVerseActions(Map<String, dynamic> verse, int verseIndex) {
    final vNum = verse['verse'] as int;
    final vText = verse['clean_text'] as String;
    final bookName = _chapterData?['book_name'] ?? '';
    final versionName = _chapterData?['version_name'] ?? widget.activeVersion.toUpperCase();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$bookName ${widget.chapter}:$vNum', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(vText, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.grey.shade700)),
              const Divider(height: 20),
              ListTile(
                leading: const Icon(Icons.share, color: Colors.green),
                title: const Text('Share Verse'),
                subtitle: const Text('Share to WhatsApp, Facebook & more'),
                onTap: () {
                  Navigator.pop(ctx);
                  SharePlus.instance.share(
                    ShareParams(
                      text: '"$vText"\n— $bookName ${widget.chapter}:$vNum ($versionName)\n\nShared via Verityra Bible',
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.volume_up, color: Colors.deepOrange),
                title: const Text('Listen from This Verse'),
                subtitle: const Text('Audio Bible with live word highlighting'),
                onTap: () {
                  Navigator.pop(ctx);
                  _speakVerseAt(verseIndex);
                },
              ),
              ListTile(
                leading: const Icon(Icons.compare_arrows, color: VerityraTheme.navy),
                title: const Text('Compare Across All Versions'),
                subtitle: const Text('View side-by-side in 15 translations'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showComparisonSheet(vNum);
                },
              ),
              ListTile(
                leading: const Icon(Icons.psychology, color: Colors.teal),
                title: const Text('Ask AI Bible Teacher'),
                subtitle: const Text('Get context, cross-references & application'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showAiExplainSheet(vNum);
                },
              ),
              ListTile(
                leading: const Icon(Icons.account_tree_outlined, color: Colors.indigo),
                title: const Text('Scripture Connection'),
                subtitle: const Text('Follow a chain of related passages'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showConnectionsSheet(widget.bookNumber, widget.chapter, vNum);
                },
              ),
              ListTile(
                leading: const Icon(Icons.bookmark_add, color: VerityraTheme.gold),
                title: const Text('Bookmark Verse'),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!widget.api.isAuthenticated) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Sign in on the Grow tab to save bookmarks.')),
                    );
                    return;
                  }
                  await widget.api.saveBookmark(widget.activeVersion, widget.bookNumber, widget.chapter, vNum, 'gold');
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Verse bookmarked!')));
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showComparisonSheet(int verseNum) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => FutureBuilder<Map<String, dynamic>>(
        future: widget.api.compareVerse(widget.bookNumber, widget.chapter, verseNum),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()));
          }
          if (snap.hasError || !snap.hasData) {
            return SizedBox(height: 200, child: Center(child: Text('Error: ${snap.error}')));
          }
          final comps = snap.data!['comparisons'] as List<dynamic>;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.8,
            builder: (_, ctrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Compare ${snap.data!['reference']} (${comps.length} Versions)',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    controller: ctrl,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: comps.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, i) {
                      final c = comps[i];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${c['version_name']} (${c['language_name']})',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: VerityraTheme.navy, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(c['clean_text'] as String, style: const TextStyle(fontSize: 15, height: 1.4)),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showConnectionsSheet(int bookNum, int chNum, int verseNum) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => FutureBuilder<Map<String, dynamic>>(
        future: widget.api.getScriptureConnections(bookNum, chNum, verseNum, widget.activeVersion),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()));
          }
          if (snap.hasError || !snap.hasData) {
            return SizedBox(height: 200, child: Center(child: Text('Error: ${snap.error}')));
          }
          final conns = snap.data!['connections'] as List<dynamic>;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            builder: (_, ctrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Scripture Connections • ${snap.data!['source_reference']}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: conns.isEmpty
                      ? const Center(child: Text('No connected passages found.'))
                      : ListView.separated(
                          controller: ctrl,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: conns.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (_, i) {
                            final c = conns[i];
                            return ListTile(
                              title: Text(c['reference'] as String, style: const TextStyle(fontWeight: FontWeight.bold, color: VerityraTheme.navy)),
                              subtitle: Text(c['clean_text'] as String, maxLines: 3, overflow: TextOverflow.ellipsis),
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.account_tree_outlined, size: 20),
                                    tooltip: 'Follow chain',
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _showConnectionsSheet(c['book_number'] as int, c['chapter'] as int, c['verse'] as int);
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.menu_book, size: 20),
                                    tooltip: 'Read chapter',
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      widget.onLocationChanged(c['book_number'] as int, c['chapter'] as int);
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showAiExplainSheet(int verseNum) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => FutureBuilder<Map<String, dynamic>>(
        future: widget.api.explainVerse(widget.bookNumber, widget.chapter, verseNum, widget.activeVersion),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()));
          }
          if (snap.hasError || !snap.hasData) {
            return SizedBox(height: 200, child: Center(child: Text('Error: ${snap.error}')));
          }
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.75,
            builder: (_, ctrl) => ListView(
              controller: ctrl,
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'AI Explanation • ${snap.data!['reference']}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(snap.data!['explanation'] as String, style: const TextStyle(fontSize: 15, height: 1.5)),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalChapters = (_chapterData?['total_chapters'] as int?) ?? 1;
    final bookName = (_chapterData?['book_name'] as String?) ?? 'Book ${widget.bookNumber}';
    final verses = (_chapterData?['verses'] as List<dynamic>?) ?? [];

    return Column(
      children: [
        Material(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                ActionChip(
                  avatar: const Icon(Icons.menu_book, size: 16),
                  label: Text('$bookName ${widget.chapter}'),
                  onPressed: _openBookPicker,
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: Text(widget.activeVersion.toUpperCase()),
                  onPressed: _openVersionPicker,
                ),
                const Spacer(),
                InkWell(
                  onTap: () {
                    if (_isSpeaking) {
                      _stopAudio();
                    } else {
                      _speakVerseAt(0);
                    }
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: _isSpeaking ? VerityraTheme.gold.withValues(alpha: 0.18) : VerityraTheme.navy.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _isSpeaking ? VerityraTheme.gold : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isSpeaking ? Icons.graphic_eq_rounded : Icons.headphones_rounded,
                          size: 18,
                          color: _isSpeaking ? VerityraTheme.gold : VerityraTheme.navy,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _isSpeaking ? 'Playing' : 'Listen',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _isSpeaking ? VerityraTheme.gold : VerityraTheme.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(icon: const Icon(Icons.search), onPressed: _openSearchSheet),
              ],
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const VerityraLoader(message: 'Opening Scripture...')
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 10),
                            ElevatedButton(onPressed: _loadChapter, child: const Text('Retry')),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
                      itemCount: verses.length,
                      itemBuilder: (_, i) {
                        final v = verses[i] as Map<String, dynamic>;
                        final text = v['clean_text'] as String;
                        final isActiveVerse = _isSpeaking && _speakingVerseIdx == i;
                        final hasWordRange = isActiveVerse && _wordStart >= 0 && _wordEnd > _wordStart && _wordEnd <= text.length;

                        final List<TextSpan> textSpans;
                        if (hasWordRange) {
                          textSpans = [
                            TextSpan(text: text.substring(0, _wordStart)),
                            TextSpan(
                              text: text.substring(_wordStart, _wordEnd),
                              style: TextStyle(
                                color: VerityraTheme.navy,
                                backgroundColor: VerityraTheme.gold.withValues(alpha: 0.45),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            TextSpan(text: text.substring(_wordEnd)),
                          ];
                        } else {
                          textSpans = [TextSpan(text: text)];
                        }

                        return InkWell(
                          onTap: () => _openVerseActions(v, i),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            decoration: isActiveVerse
                                ? BoxDecoration(
                                    color: VerityraTheme.gold.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  )
                                : null,
                            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                            child: RichText(
                              text: TextSpan(
                                style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.55, fontSize: 16.5),
                                children: [
                                  TextSpan(
                                    text: '${v['verse']}  ',
                                    style: const TextStyle(
                                      color: VerityraTheme.gold,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  ...textSpans,
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
        if (_isSpeaking)
          Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: VerityraTheme.navy,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.graphic_eq_rounded, color: VerityraTheme.gold, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Audio Bible • $bookName ${widget.chapter}:${verses.isNotEmpty && (_speakingVerseIdx ?? 0) < verses.length ? verses[_speakingVerseIdx ?? 0]['verse'] : 1}',
                        style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        _voiceGender == 'man' ? 'Man Voice' : 'Woman Voice',
                        style: const TextStyle(color: VerityraTheme.gold, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      return states.contains(WidgetState.selected) ? VerityraTheme.gold : Colors.white.withValues(alpha: 0.12);
                    }),
                    foregroundColor: WidgetStateProperty.resolveWith((states) {
                      return states.contains(WidgetState.selected) ? VerityraTheme.navy : Colors.white;
                    }),
                  ),
                  segments: const [
                    ButtonSegment(value: 'man', icon: Icon(Icons.man_rounded, size: 16), label: Text('Man', style: TextStyle(fontSize: 11))),
                    ButtonSegment(value: 'woman', icon: Icon(Icons.woman_rounded, size: 16), label: Text('Woman', style: TextStyle(fontSize: 11))),
                  ],
                  selected: {_voiceGender},
                  onSelectionChanged: (sel) async {
                    final g = sel.first;
                    final idx = _speakingVerseIdx ?? 0;
                    await _applyVoiceGender(g);
                    if (mounted) setState(() {});
                    await _tts.stop();
                    await _speakVerseAt(idx);
                  },
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(Icons.stop_circle_rounded, color: Colors.redAccent),
                  tooltip: 'Stop Audio',
                  onPressed: _stopAudio,
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              OutlinedButton.icon(
                onPressed: widget.chapter > 1
                    ? () => widget.onLocationChanged(widget.bookNumber, widget.chapter - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
                label: const Text('Prev'),
              ),
              Text('Chapter ${widget.chapter} of $totalChapters', style: const TextStyle(fontSize: 13)),
              OutlinedButton.icon(
                onPressed: widget.chapter < totalChapters
                    ? () => widget.onLocationChanged(widget.bookNumber, widget.chapter + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
                label: const Text('Next'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
