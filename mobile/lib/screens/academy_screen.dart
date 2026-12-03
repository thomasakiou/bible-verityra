import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/verityra_loading.dart';

class AcademyScreen extends StatefulWidget {
  final ApiService api;
  final void Function(int bookNumber, int chapter) onOpenChapter;

  const AcademyScreen({super.key, required this.api, required this.onOpenChapter});

  @override
  State<AcademyScreen> createState() => _AcademyScreenState();
}

class _AcademyScreenState extends State<AcademyScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<dynamic> _characters = [];
  List<dynamic> _timeline = [];
  List<dynamic> _geography = [];
  List<dynamic> _familyLessons = [];
  bool _loading = true;

  // Sermon Builder state
  final TextEditingController _sermonTopicCtrl = TextEditingController();
  Map<String, dynamic>? _sermonOutline;
  bool _buildingSermon = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.getCharacters(),
        widget.api.getTimeline(),
        widget.api.getGeography(),
        widget.api.getFamilyLessons(),
      ]);
      if (mounted) {
        setState(() {
          _characters = results[0];
          _timeline = results[1];
          _geography = results[2];
          _familyLessons = results[3];
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _sermonTopicCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bible Academy'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.person_search), text: 'Characters'),
            Tab(icon: Icon(Icons.timeline), text: 'Timeline'),
            Tab(icon: Icon(Icons.map_outlined), text: 'Geography'),
            Tab(icon: Icon(Icons.menu_book), text: 'Sermon Builder'),
            Tab(icon: Icon(Icons.family_restroom), text: 'Family Mode'),
          ],
        ),
      ),
      body: _loading
          ? const VerityraLoader(message: 'Loading Bible Academy...')
          : TabBarView(
              controller: _tabController,
              children: [
                _buildCharactersList(),
                _buildTimelineList(),
                _buildGeographyTab(),
                _buildSermonBuilderTab(),
                _buildFamilyModeTab(),
              ],
            ),
    );
  }

  Widget _buildCharactersList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _characters.length,
      itemBuilder: (_, i) {
        final c = _characters[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: VerityraTheme.navy,
              foregroundColor: VerityraTheme.gold,
              child: Text((c['name'] as String)[0], style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            title: Text(c['name'] as String, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text('${c['learning_experience']}\n${c['biography']}', maxLines: 3, overflow: TextOverflow.ellipsis),
            isThreeLine: true,
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CharacterDetailScreen(
                    api: widget.api,
                    slug: c['slug'] as String,
                    onOpenChapter: (bn, ch) {
                      Navigator.pop(context); // pop detail
                      Navigator.pop(context); // pop academy
                      widget.onOpenChapter(bn, ch);
                    },
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildTimelineList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _timeline.length,
      itemBuilder: (_, i) {
        final e = _timeline[i];
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: VerityraTheme.gold,
                  foregroundColor: Colors.white,
                  child: Text('${e['order_index']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
                if (i < _timeline.length - 1)
                  Container(width: 2, height: 95, color: VerityraTheme.gold.withValues(alpha: 0.4)),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${e['era']} • ${e['approx_date']}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: VerityraTheme.gold)),
                      const SizedBox(height: 4),
                      Text(e['title'] as String, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(e['description'] as String, style: const TextStyle(fontSize: 13.5)),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onOpenChapter(e['book_number'] as int, e['chapter'] as int);
                          },
                          icon: const Icon(Icons.menu_book, size: 16),
                          label: Text('Read ${e['reference']}'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildGeographyTab() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _geography.length,
      itemBuilder: (_, i) {
        final g = _geography[i];
        final events = (g['key_events'] as List<dynamic>?)?.cast<String>() ?? [];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.location_on, color: VerityraTheme.gold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('${g['name']} (${g['region']})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                    Text('${(g['latitude'] as num).toStringAsFixed(2)}°, ${(g['longitude'] as num).toStringAsFixed(2)}°',
                        style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(g['significance'] as String, style: const TextStyle(height: 1.4)),
                if (events.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: events.map((ev) => Chip(label: Text(ev, style: const TextStyle(fontSize: 11.5)))).toList(),
                  ),
                ],
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onOpenChapter(g['book_number'] as int, g['chapter'] as int);
                    },
                    icon: const Icon(Icons.menu_book, size: 16),
                    label: Text('Read ${g['reference']}'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSermonBuilderTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Sermon & Study Outline Builder', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('Enter a topic or passage to generate an outline, supporting scriptures, and discussion questions.',
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                const SizedBox(height: 12),
                TextField(
                  controller: _sermonTopicCtrl,
                  decoration: InputDecoration(
                    hintText: 'e.g. Forgiveness, Courage, Loving Your Neighbor',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _buildingSermon
                        ? null
                        : () async {
                            if (_sermonTopicCtrl.text.trim().length < 3) return;
                            setState(() => _buildingSermon = true);
                            try {
                              final res = await widget.api.buildSermonOutline(_sermonTopicCtrl.text.trim(), 'kjvpce');
                              if (mounted) setState(() => _sermonOutline = res);
                            } finally {
                              if (mounted) setState(() => _buildingSermon = false);
                            }
                          },
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Generate Sermon Outline'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_buildingSermon) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (_sermonOutline != null && !_buildingSermon) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_sermonOutline!['title'] as String, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  Text('Key Scripture: ${_sermonOutline!['key_scripture']}', style: const TextStyle(color: VerityraTheme.gold, fontWeight: FontWeight.w600)),
                  const Divider(height: 20),
                  ...((_sermonOutline!['outline'] as List<dynamic>).map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p['point'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                            Text(p['detail'] as String),
                          ],
                        ),
                      ))),
                  const Divider(height: 20),
                  const Text('Supporting Scriptures', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  ...((_sermonOutline!['supporting_verses'] as List<dynamic>).map((v) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('• ${v['reference']}: "${v['text']}"', style: const TextStyle(fontSize: 13.5, height: 1.35)),
                      ))),
                  const Divider(height: 20),
                  const Text('Discussion Questions', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  ...((_sermonOutline!['discussion_questions'] as List<dynamic>).map((q) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• $q'),
                      ))),
                  const SizedBox(height: 10),
                  Text('Closing Prayer: ${_sermonOutline!['closing_prayer']}', style: const TextStyle(fontStyle: FontStyle.italic)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _showAddFamilyLessonDialog() {
    if (!widget.api.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in on the Grow tab to create a Family Bible Lesson.')));
      return;
    }
    final titleCtrl = TextEditingController();
    final ageCtrl = TextEditingController(text: 'Ages 6-10');
    final refCtrl = TextEditingController();
    final storyCtrl = TextEditingController();
    final actCtrl = TextEditingController();
    final qCtrl = TextEditingController();
    final aCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Family Bible Lesson'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Lesson Title')),
              TextField(controller: ageCtrl, decoration: const InputDecoration(labelText: 'Age Group')),
              TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Scripture Reference')),
              TextField(controller: storyCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Story Summary')),
              TextField(controller: actCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Family Activity')),
              TextField(controller: qCtrl, decoration: const InputDecoration(labelText: 'Kids Quiz Question')),
              TextField(controller: aCtrl, decoration: const InputDecoration(labelText: 'Quiz Answer')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().length < 2 || storyCtrl.text.trim().length < 4) return;
              await widget.api.createFamilyLesson(
                title: titleCtrl.text.trim(),
                ageGroup: ageCtrl.text.trim(),
                scriptureReference: refCtrl.text.trim(),
                storySummary: storyCtrl.text.trim(),
                familyActivity: actCtrl.text.trim(),
                quizQuestion: qCtrl.text.trim(),
                quizAnswer: aCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              _loadData();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  final Set<int> _revealedAnswers = {};
  final Set<int> _completedLessons = {};

  Widget _buildFamilyModeTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddFamilyLessonDialog,
        icon: const Icon(Icons.add),
        label: const Text('Create Lesson'),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _familyLessons.length,
        itemBuilder: (_, i) {
          final f = _familyLessons[i];
          final id = f['id'] as int;
          final revealed = _revealedAnswers.contains(id);
          final completed = _completedLessons.contains(id);
          return Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text(f['title'] as String, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                      Chip(label: Text(f['age_group'] as String)),
                    ],
                  ),
                  Text(f['scripture_reference'] as String, style: const TextStyle(color: VerityraTheme.gold, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  const Text('Story', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text(f['story_summary'] as String, style: const TextStyle(height: 1.4)),
                  const SizedBox(height: 8),
                  const Text('Family Activity', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text(f['family_activity'] as String, style: const TextStyle(height: 1.4)),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: VerityraTheme.navy.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Kids Quiz: ${f['quiz_question']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        if (revealed)
                          Text('Answer: ${f['quiz_answer']}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold))
                        else
                          TextButton.icon(
                            onPressed: () => setState(() => _revealedAnswers.add(id)),
                            icon: const Icon(Icons.visibility, size: 16),
                            label: const Text('Reveal Answer'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: completed
                        ? const Chip(avatar: Icon(Icons.check_circle, color: Colors.green, size: 18), label: Text('Completed'))
                        : OutlinedButton.icon(
                            onPressed: () async {
                              setState(() => _completedLessons.add(id));
                              await widget.api.addLocalPoints(2.0);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Family lesson completed! +2 points')));
                              }
                            },
                            icon: const Icon(Icons.celebration, size: 16),
                            label: const Text('Mark Completed (+2 pts)'),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class CharacterDetailScreen extends StatefulWidget {
  final ApiService api;
  final String slug;
  final void Function(int bookNumber, int chapter) onOpenChapter;

  const CharacterDetailScreen({
    super.key,
    required this.api,
    required this.slug,
    required this.onOpenChapter,
  });

  @override
  State<CharacterDetailScreen> createState() => _CharacterDetailScreenState();
}

class _CharacterDetailScreenState extends State<CharacterDetailScreen> {
  Map<String, dynamic>? _char;
  bool _loading = true;
  int? _quizSelection;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.getCharacterDetail(widget.slug);
      if (mounted) setState(() => _char = data);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    if (_char == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Character not found')));
    }

    final c = _char!;
    final passages = (c['relevant_passages'] as List<dynamic>?) ?? [];
    final events = (c['major_events'] as List<dynamic>?) ?? [];
    final strengths = (c['strengths'] as List<dynamic>?) ?? [];
    final weaknesses = (c['weaknesses'] as List<dynamic>?) ?? [];
    final lessons = (c['modern_lessons'] as List<dynamic>?) ?? [];
    final quizzes = (c['quizzes'] as List<dynamic>?) ?? [];

    return Scaffold(
      appBar: AppBar(title: Text(c['name'] as String)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [VerityraTheme.navy, Color(0xFF2B4270)]),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c['name'] as String, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(c['learning_experience'] as String, style: const TextStyle(color: VerityraTheme.gold, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard('Biography', c['biography'] as String),
          _sectionCard('Historical Background', c['historical_background'] as String),
          _listCard('Major Life Events', events.cast<String>(), Icons.flag),
          _listCard('Strengths', strengths.cast<String>(), Icons.thumb_up_alt_outlined),
          _listCard('Weaknesses', weaknesses.cast<String>(), Icons.warning_amber_outlined),
          _listCard('Lessons for Modern Christians', lessons.cast<String>(), Icons.lightbulb_outline),
          if (passages.isNotEmpty)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Relevant Bible Passages', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    ...passages.map((p) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.menu_book, color: VerityraTheme.gold),
                          title: Text(p['reference'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(p['summary'] as String),
                          trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                          onTap: () => widget.onOpenChapter(p['book_number'] as int, p['chapter'] as int),
                        )),
                  ],
                ),
              ),
            ),
          if (quizzes.isNotEmpty) _buildCharacterQuiz(quizzes.first as Map<String, dynamic>),
        ],
      ),
    );
  }

  Widget _sectionCard(String title, String body) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 6),
              Text(body, style: const TextStyle(height: 1.45)),
            ],
          ),
        ),
      );

  Widget _listCard(String title, List<String> items, IconData icon) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 8),
              ...items.map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, size: 16, color: VerityraTheme.gold),
                        const SizedBox(width: 8),
                        Expanded(child: Text(item, style: const TextStyle(height: 1.35))),
                      ],
                    ),
                  )),
            ],
          ),
        ),
      );

  Widget _buildCharacterQuiz(Map<String, dynamic> q) {
    final opts = (q['options'] as List<dynamic>).cast<String>();
    final correct = q['correct_index'] as int;
    return Card(
      margin: const EdgeInsets.only(bottom: 24),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Character Quick Quiz', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: VerityraTheme.gold)),
            const SizedBox(height: 8),
            Text(q['question'] as String, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            const SizedBox(height: 10),
            ...List.generate(opts.length, (i) {
              Color? bg;
              if (_quizSelection != null) {
                if (i == correct) {
                  bg = Colors.green.withValues(alpha: 0.16);
                } else if (i == _quizSelection) {
                  bg = Colors.red.withValues(alpha: 0.16);
                }
              }
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.grey.shade300)),
                child: ListTile(
                  dense: true,
                  title: Text(opts[i]),
                  onTap: _quizSelection == null ? () => setState(() => _quizSelection = i) : null,
                ),
              );
            }),
            if (_quizSelection != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('${q['reference']}: ${q['explanation']}', style: const TextStyle(fontSize: 13)),
              ),
          ],
        ),
      ),
    );
  }
}
