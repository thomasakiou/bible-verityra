import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/verityra_loading.dart';

class GrowScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onAuthChanged;

  const GrowScreen({super.key, required this.api, required this.onAuthChanged});

  @override
  State<GrowScreen> createState() => _GrowScreenState();
}

class _GrowScreenState extends State<GrowScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<dynamic> _plans = [];
  List<dynamic> _prayers = [];
  List<dynamic> _journal = [];
  List<dynamic> _bookmarks = [];
  String _journalFilter = 'all';
  bool _loading = true;

  static const List<(String code, String label)> _journalTypes = [
    ('personal_prayer', 'Personal Prayer'),
    ('testimony', 'Testimony'),
    ('lesson', 'Lesson Learned'),
    ('reflection', 'Personal Reflection'),
    ('prayer_request', 'Prayer Request'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final plans = await widget.api.getReadingPlans();
      List<dynamic> prayers = [];
      List<dynamic> journal = [];
      List<dynamic> bookmarks = [];
      if (widget.api.isAuthenticated) {
        final res = await Future.wait([
          widget.api.getPrayers(),
          widget.api.getJournalEntries(entryType: _journalFilter),
          widget.api.getBookmarks(),
        ]);
        prayers = res[0];
        journal = res[1];
        bookmarks = res[2];
      }
      if (mounted) {
        setState(() {
          _plans = plans;
          _prayers = prayers;
          _journal = journal;
          _bookmarks = bookmarks;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showAuthDialog() {
    final emailCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final pwCtrl = TextEditingController();
    bool isRegister = false;
    String? err;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(isRegister ? 'Create Verityra Account' : 'Sign In'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isRegister)
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Display Name'),
                ),
              TextField(
                controller: emailCtrl,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              TextField(
                controller: pwCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => setDlgState(() => isRegister = !isRegister),
              child: Text(isRegister ? 'Already have an account?' : 'Create account'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  if (isRegister) {
                    await widget.api.register(emailCtrl.text, nameCtrl.text, pwCtrl.text);
                  } else {
                    await widget.api.login(emailCtrl.text, pwCtrl.text);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  widget.onAuthChanged();
                  _loadData();
                } catch (e) {
                  setDlgState(() => err = e.toString().replaceFirst('Exception: ', ''));
                }
              },
              child: Text(isRegister ? 'Register' : 'Sign In'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddPrayerDialog() {
    final titleCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Prayer Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Prayer Title')),
            TextField(controller: detailsCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Details')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().length < 2) return;
              await widget.api.createPrayer(titleCtrl.text.trim(), detailsCtrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              _loadData();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showAddJournalDialog() {
    String selectedType = 'personal_prayer';
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('New Spiritual Journal Entry'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedType,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: _journalTypes
                      .map((t) => DropdownMenuItem(value: t.$1, child: Text(t.$2)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlgState(() => selectedType = v);
                  },
                ),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
                TextField(controller: contentCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Write your thoughts...')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().length < 2 || contentCtrl.text.trim().length < 2) return;
                await widget.api.createJournalEntry(selectedType, titleCtrl.text.trim(), contentCtrl.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
                _loadData();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _openPlanDetail(Map<String, dynamic> plan) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => FutureBuilder<Map<String, dynamic>>(
        future: widget.api.getReadingPlanDetail(plan['id'] as int),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()));
          }
          if (!snap.hasData) {
            return const SizedBox(height: 200, child: Center(child: Text('Could not load plan details.')));
          }
          final days = (snap.data!['days'] as List<dynamic>);
          var completed = Set<int>.from((snap.data!['completed_days'] as List<dynamic>).cast<int>());

          return StatefulBuilder(
            builder: (ctx, setSheetState) => DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.8,
              builder: (_, ctrl) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(plan['title'] as String, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: ctrl,
                      itemCount: days.length,
                      itemBuilder: (_, i) {
                        final d = days[i] as Map<String, dynamic>;
                        final dayNum = d['day_number'] as int;
                        final done = completed.contains(dayNum);
                        return CheckboxListTile(
                          value: done,
                          title: Text('Day $dayNum: ${d['title']}'),
                          subtitle: Text('${d['canonical_name']} ${d['start_chapter']}${d['end_chapter'] != d['start_chapter'] ? '-${d['end_chapter']}' : ''}'),
                          onChanged: (_) async {
                            if (!widget.api.isAuthenticated) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Sign in to track reading plan progress.')),
                              );
                              return;
                            }
                            final updated = await widget.api.togglePlanDay(plan['id'] as int, dayNum);
                            setSheetState(() => completed = Set<int>.from(updated.cast<int>()));
                            widget.onAuthChanged();
                            _loadData();
                          },
                        );
                      },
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

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (!widget.api.isAuthenticated)
          MaterialBanner(
            content: const Text('Sign in to sync prayers, journal, reading plans, and bookmarks.'),
            actions: [
              TextButton(onPressed: _showAuthDialog, child: const Text('Sign In / Register')),
            ],
          ),
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Prayer Centre'),
            Tab(text: 'Journal'),
            Tab(text: 'Reading Plans'),
            Tab(text: 'Saved'),
          ],
        ),
        Expanded(
          child: _loading
              ? const VerityraLoader(message: 'Loading Spiritual Growth...')
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildPrayerTab(),
                    _buildJournalTab(),
                    _buildPlansTab(),
                    _buildSavedTab(),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildPrayerTab() {
    if (!widget.api.isAuthenticated) {
      return Center(
        child: FilledButton(onPressed: _showAuthDialog, child: const Text('Sign in to use Prayer Journey Tracker')),
      );
    }
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddPrayerDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Prayer'),
      ),
      body: _prayers.isEmpty
          ? const Center(child: Text('No prayer requests yet. Tap + Add Prayer to begin.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _prayers.length,
              itemBuilder: (_, i) {
                final p = _prayers[i];
                final status = p['status'] as String;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text(p['title'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${p['details'] ?? ''}\nStatus: ${status.toUpperCase()}'),
                    isThreeLine: true,
                    trailing: PopupMenuButton<String>(
                      onSelected: (newStatus) async {
                        await widget.api.updatePrayerStatus(p['id'] as int, newStatus);
                        _loadData();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'ongoing', child: Text('Mark Ongoing')),
                        PopupMenuItem(value: 'awaiting', child: Text('Mark Awaiting')),
                        PopupMenuItem(value: 'answered', child: Text('Mark Answered')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildJournalTab() {
    if (!widget.api.isAuthenticated) {
      return Center(
        child: FilledButton(onPressed: _showAuthDialog, child: const Text('Sign in to keep your Spiritual Journal')),
      );
    }
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddJournalDialog,
        icon: const Icon(Icons.edit_note),
        label: const Text('New Entry'),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('All'),
                    selected: _journalFilter == 'all',
                    onSelected: (_) {
                      setState(() => _journalFilter = 'all');
                      _loadData();
                    },
                  ),
                ),
                ..._journalTypes.map(
                  (t) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t.$2),
                      selected: _journalFilter == t.$1,
                      onSelected: (_) {
                        setState(() => _journalFilter = t.$1);
                        _loadData();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _journal.isEmpty
                ? const Center(child: Text('No journal entries yet. Tap + New Entry to record prayers, testimonies, or lessons.'))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _journal.length,
                    itemBuilder: (_, i) {
                      final j = _journal[i];
                      final typeLabel = _journalTypes
                          .firstWhere((t) => t.$1 == j['entry_type'], orElse: () => ('reflection', 'Reflection'))
                          .$2;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(j['title'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('$typeLabel\n${j['content']}'),
                          isThreeLine: true,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlansTab() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _plans.length,
      itemBuilder: (_, i) {
        final plan = _plans[i] as Map<String, dynamic>;
        final completed = (plan['completed_days'] as List<dynamic>?)?.length ?? 0;
        final total = plan['duration_days'] as int;
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _openPlanDetail(plan),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(plan['title'] as String, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      Chip(label: Text('$total Days')),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(plan['description'] as String, style: TextStyle(color: Colors.grey.shade700)),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: total > 0 ? completed / total : 0, color: VerityraTheme.gold),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('$completed / $total days completed', style: const TextStyle(fontSize: 12)),
                      const Text('Tap to open →', style: TextStyle(fontSize: 12, color: VerityraTheme.gold, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSavedTab() {
    if (!widget.api.isAuthenticated) {
      return Center(
        child: FilledButton(onPressed: _showAuthDialog, child: const Text('Sign in to view bookmarks')),
      );
    }
    if (_bookmarks.isEmpty) {
      return const Center(child: Text('No bookmarked verses yet. Tap any verse while reading to save it.'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _bookmarks.length,
      itemBuilder: (_, i) {
        final b = _bookmarks[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: const Icon(Icons.bookmark, color: VerityraTheme.gold),
            title: Text('${b['canonical_name']} ${b['chapter']}:${b['verse']} (${(b['version_code'] as String).toUpperCase()})'),
            subtitle: Text(b['verse_text'] ?? ''),
          ),
        );
      },
    );
  }
}
