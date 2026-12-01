import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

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

  @override
  void initState() {
    super.initState();
    _loadInitial();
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
        setState(() {
          _downloadedVersions = downloaded.toSet();
          _versions = results[0] as List<dynamic>;
          _books = results[1] as List<dynamic>;
          _chapterData = results[2] as Map<String, dynamic>;
          _loading = false;
        });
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.getChapter(widget.activeVersion, widget.bookNumber, widget.chapter);
      if (mounted) setState(() => _chapterData = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openVersionPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          builder: (_, ctrl) => Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Select or Download Bible Version', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              Expanded(
                child: ListView.builder(
                  controller: ctrl,
                  itemCount: _versions.length,
                  itemBuilder: (_, i) {
                    final v = _versions[i];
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
                            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                          else
                            IconButton(
                              icon: Icon(
                                isDownloaded ? Icons.offline_pin : Icons.download_for_offline_outlined,
                                color: isDownloaded ? Colors.green : Colors.grey,
                              ),
                              tooltip: isDownloaded ? 'Downloaded for offline' : 'Download for offline',
                              onPressed: () async {
                                if (isDownloaded) return;
                                setModalState(() => _downloadingCode = code);
                                setState(() => _downloadingCode = code);
                                try {
                                  await widget.api.downloadVersionForOffline(code);
                                  final updated = await widget.api.getDownloadedVersions();
                                  setModalState(() => _downloadedVersions = updated.toSet());
                                  if (mounted) setState(() => _downloadedVersions = updated.toSet());
                                } finally {
                                  setModalState(() => _downloadingCode = null);
                                  if (mounted) setState(() => _downloadingCode = null);
                                }
                              },
                            ),
                          if (selected) const Icon(Icons.check_circle, color: VerityraTheme.gold),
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
        ),
      ),
    );
  }

  void _openBookPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (_, ctrl) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Select Book & Chapter', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: ListView.builder(
                controller: ctrl,
                itemCount: _books.length,
                itemBuilder: (_, i) {
                  final b = _books[i];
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

  void _openVerseActions(Map<String, dynamic> verse) {
    final vNum = verse['verse'] as int;
    final vText = verse['clean_text'] as String;
    final bookName = _chapterData?['book_name'] ?? '';

    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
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
                IconButton(icon: const Icon(Icons.search), onPressed: _openSearchSheet),
              ],
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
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
                        return InkWell(
                          onTap: () => _openVerseActions(v),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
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
                                  TextSpan(text: v['clean_text'] as String),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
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
