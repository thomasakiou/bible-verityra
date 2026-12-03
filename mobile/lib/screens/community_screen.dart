import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/verityra_loading.dart';

class CommunityScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onChallengeUsers;

  const CommunityScreen({super.key, required this.api, required this.onChallengeUsers});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<dynamic> _posts = [];
  List<dynamic> _groups = [];
  List<dynamic> _sessions = [];
  String _postFilter = 'all';
  bool _loading = true;

  static const List<(String code, String label)> _postTypes = [
    ('reflection', 'Scripture Reflection'),
    ('discussion', 'Passage Discussion'),
    ('testimony', 'Testimony'),
    ('prayer_request', 'Prayer Request'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        widget.api.getCommunityPosts(postType: _postFilter),
        widget.api.getCommunityGroups(),
        widget.api.getStudySessions(),
      ]);
      if (mounted) {
        setState(() {
          _posts = res[0];
          _groups = res[1];
          _sessions = res[2];
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _requireAuth() {
    if (widget.api.isAuthenticated) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Please sign in on the Grow tab to participate in Community.')),
    );
    return false;
  }

  void _showCreatePostDialog() {
    if (!_requireAuth()) return;
    String postType = 'reflection';
    final titleCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    final contentCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Share with Community'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: postType,
                  decoration: const InputDecoration(labelText: 'Post Type'),
                  items: _postTypes.map((t) => DropdownMenuItem(value: t.$1, child: Text(t.$2))).toList(),
                  onChanged: (v) {
                    if (v != null) setDlgState(() => postType = v);
                  },
                ),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
                TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Scripture Reference (optional)')),
                TextField(controller: contentCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Message')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().length < 2 || contentCtrl.text.trim().length < 2) return;
                await widget.api.createCommunityPost(
                  postType: postType,
                  scriptureReference: refCtrl.text.trim().isEmpty ? null : refCtrl.text.trim(),
                  title: titleCtrl.text.trim(),
                  content: contentCtrl.text.trim(),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _loadAll();
              },
              child: const Text('Post'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateGroupDialog() {
    if (!_requireAuth()) return;
    String groupType = 'study_group';
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Create Group'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: groupType,
                decoration: const InputDecoration(labelText: 'Group Type'),
                items: const [
                  DropdownMenuItem(value: 'study_group', child: Text('Bible Study Group')),
                  DropdownMenuItem(value: 'church_group', child: Text('Church Group')),
                ],
                onChanged: (v) {
                  if (v != null) setDlgState(() => groupType = v);
                },
              ),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Group Name')),
              TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Description')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().length < 2 || descCtrl.text.trim().length < 4) return;
                await widget.api.createCommunityGroup(nameCtrl.text.trim(), groupType, descCtrl.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
                _loadAll();
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateSessionDialog() {
    if (!_requireAuth()) return;
    final titleCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    final whenCtrl = TextEditingController();
    final linkCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Organize Online Bible Study'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Session Title')),
              TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Passage (e.g. Romans 8)')),
              TextField(controller: whenCtrl, decoration: const InputDecoration(labelText: 'Date & Time (e.g. Friday 7:00 PM)')),
              TextField(controller: linkCtrl, decoration: const InputDecoration(labelText: 'Meeting Link (optional)')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().length < 3 || whenCtrl.text.trim().length < 3) return;
              await widget.api.createStudySession(
                title: titleCtrl.text.trim(),
                scriptureReference: refCtrl.text.trim().isEmpty ? null : refCtrl.text.trim(),
                scheduledAt: whenCtrl.text.trim(),
                meetingLink: linkCtrl.text.trim().isEmpty ? null : linkCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              _loadAll();
            },
            child: const Text('Schedule'),
          ),
        ],
      ),
    );
  }

  void _openCommentsSheet(Map<String, dynamic> post) {
    final commentCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => FutureBuilder<List<dynamic>>(
        future: widget.api.getPostComments(post['id'] as int),
        builder: (_, snap) {
          var comments = snap.data ?? [];
          return StatefulBuilder(
            builder: (ctx, setSheetState) => Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(post['title'] as String, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (snap.connectionState == ConnectionState.waiting)
                    const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                  else if (comments.isEmpty)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('No comments yet. Start the discussion!'))
                  else
                    SizedBox(
                      height: 200,
                      child: ListView.builder(
                        itemCount: comments.length,
                        itemBuilder: (_, i) {
                          final c = comments[i];
                          return ListTile(
                            dense: true,
                            title: Text(c['author_name'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(c['content'] as String),
                          );
                        },
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: commentCtrl,
                          decoration: const InputDecoration(hintText: 'Write a comment...'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.send),
                        onPressed: () async {
                          if (!_requireAuth() || commentCtrl.text.trim().isEmpty) return;
                          await widget.api.addPostComment(post['id'] as int, commentCtrl.text.trim());
                          commentCtrl.clear();
                          final updated = await widget.api.getPostComments(post['id'] as int);
                          setSheetState(() => comments = updated);
                          _loadAll();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _reportPostDialog(int postId) {
    if (!_requireAuth()) return;
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Report Post for Moderation'),
        children: [
          for (final reason in ['Abuse or Harassment', 'Biblical Misinformation', 'Spam'])
            SimpleDialogOption(
              onPressed: () async {
                Navigator.pop(ctx);
                await widget.api.reportPost(postId, reason);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Thank you. Post flagged for moderation review.')),
                  );
                }
                _loadAll();
              },
              child: Text(reason),
            ),
        ],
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Christian Community'),
        actions: [
          IconButton(
            icon: const Icon(Icons.emoji_events),
            tooltip: 'Challenge Users',
            onPressed: () {
              Navigator.pop(context);
              widget.onChallengeUsers();
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: 'Fellowship Feed'),
            Tab(text: 'Groups'),
            Tab(text: 'Study Sessions'),
          ],
        ),
      ),
      body: _loading
          ? const VerityraLoader(message: 'Loading Fellowship...')
          : TabBarView(
              controller: _tabController,
              children: [
                _buildFeedTab(),
                _buildGroupsTab(),
                _buildSessionsTab(),
              ],
            ),
    );
  }

  Widget _buildFeedTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreatePostDialog,
        icon: const Icon(Icons.add_comment),
        label: const Text('Share'),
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
                    selected: _postFilter == 'all',
                    onSelected: (_) {
                      setState(() => _postFilter = 'all');
                      _loadAll();
                    },
                  ),
                ),
                ..._postTypes.map(
                  (t) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t.$2),
                      selected: _postFilter == t.$1,
                      onSelected: (_) {
                        setState(() => _postFilter = t.$1);
                        _loadAll();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _posts.isEmpty
                ? const Center(child: Text('No posts yet. Tap + Share to encourage the community!'))
                : RefreshIndicator(
                    onRefresh: _loadAll,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _posts.length,
                      itemBuilder: (_, i) {
                        final p = _posts[i] as Map<String, dynamic>;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('${p['author_name']}', style: const TextStyle(fontWeight: FontWeight.bold, color: VerityraTheme.navy)),
                                    IconButton(
                                      icon: const Icon(Icons.flag_outlined, size: 18, color: Colors.grey),
                                      tooltip: 'Report post',
                                      onPressed: () => _reportPostDialog(p['id'] as int),
                                    ),
                                  ],
                                ),
                                Text(p['title'] as String, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                if (p['scripture_reference'] != null)
                                  Text(p['scripture_reference'] as String, style: const TextStyle(color: VerityraTheme.gold, fontWeight: FontWeight.w600, fontSize: 12.5)),
                                const SizedBox(height: 6),
                                Text(p['content'] as String, style: const TextStyle(height: 1.4)),
                                const SizedBox(height: 8),
                                TextButton.icon(
                                  onPressed: () => _openCommentsSheet(p),
                                  icon: const Icon(Icons.chat_bubble_outline, size: 16),
                                  label: Text('Discuss (${p['comment_count']})'),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupsTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateGroupDialog,
        icon: const Icon(Icons.group_add),
        label: const Text('New Group'),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _groups.length,
        itemBuilder: (_, i) {
          final g = _groups[i];
          final isMember = g['is_member'] == true;
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: Icon(g['group_type'] == 'church_group' ? Icons.church : Icons.groups, color: VerityraTheme.gold),
              title: Text(g['name'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${g['description']}\n${g['member_count']} member(s)'),
              isThreeLine: true,
              trailing: isMember
                  ? const Chip(label: Text('Joined'))
                  : FilledButton(
                      onPressed: () async {
                        if (!_requireAuth()) return;
                        await widget.api.joinCommunityGroup(g['id'] as int);
                        _loadAll();
                      },
                      child: const Text('Join'),
                    ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSessionsTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateSessionDialog,
        icon: const Icon(Icons.video_call),
        label: const Text('Organize Study'),
      ),
      body: _sessions.isEmpty
          ? const Center(child: Text('No online Bible study sessions scheduled yet.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _sessions.length,
              itemBuilder: (_, i) {
                final s = _sessions[i];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: const Icon(Icons.event_available, color: VerityraTheme.navy),
                    title: Text(s['title'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Host: ${s['host_name']} • ${s['scheduled_at']}${s['scripture_reference'] != null ? '\nPassage: ${s['scripture_reference']}' : ''}'),
                    isThreeLine: true,
                  ),
                );
              },
            ),
    );
  }
}
