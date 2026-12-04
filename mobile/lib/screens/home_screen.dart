import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/verityra_loading.dart';
import 'academy_screen.dart';
import 'community_screen.dart';

class HomeScreen extends StatefulWidget {
  final ApiService api;
  final String activeVersion;
  final void Function(int tabIndex) onNavigateTab;
  final void Function(int bookNumber, int chapter) onOpenChapter;

  const HomeScreen({
    super.key,
    required this.api,
    required this.activeVersion,
    required this.onNavigateTab,
    required this.onOpenChapter,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _dailyVerse;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDaily();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeVersion != widget.activeVersion) {
      _loadDaily();
    }
  }

  Future<void> _loadDaily() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.getDailyVerse(widget.activeVersion);
      if (mounted) setState(() => _dailyVerse = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    final prefix = hour < 12
        ? 'Good morning'
        : hour < 17
            ? 'Good afternoon'
            : 'Good evening';
    final displayName = (widget.api.currentUser?['display_name'] as String?)?.trim();
    if (displayName != null && displayName.isNotEmpty) {
      return '$prefix $displayName!';
    }
    return '$prefix!';
  }

  @override
  Widget build(BuildContext context) {
    final streak = widget.api.streakDays;
    final learned = widget.api.versesLearned;
    final points = widget.api.formattedPoints;

    return RefreshIndicator(
      onRefresh: _loadDaily,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _greeting(),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            "Grow in God's Word, one day at a time.",
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey.shade600,
                ),
          ),
          const SizedBox(height: 16),
          _buildDailyVerseCard(context),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _statTile(context, '$streak', 'Day streak', Icons.local_fire_department, Colors.orange)),
              const SizedBox(width: 10),
              Expanded(child: _statTile(context, '$learned', 'Verses learned', Icons.menu_book, VerityraTheme.navy)),
              const SizedBox(width: 10),
              Expanded(child: _statTile(context, points, 'Points earned', Icons.stars, VerityraTheme.gold)),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Explore',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.45,
            children: [
              _exploreCard(
                context,
                title: 'Read the Bible',
                subtitle: '15 translations & compare',
                icon: Icons.auto_stories,
                color: VerityraTheme.navy,
                onTap: () => widget.onNavigateTab(1),
              ),
              _exploreCard(
                context,
                title: 'Ask AI',
                subtitle: 'Understand the scriptures',
                icon: Icons.psychology,
                color: Colors.teal.shade700,
                onTap: () => widget.onNavigateTab(2),
              ),
              _exploreCard(
                context,
                title: 'Bible Challenge',
                subtitle: 'Test your knowledge',
                icon: Icons.emoji_events,
                color: Colors.amber.shade800,
                onTap: () => widget.onNavigateTab(3),
              ),
              _exploreCard(
                context,
                title: 'Prayer & Plans',
                subtitle: 'Journal, prayers & plans',
                icon: Icons.favorite,
                color: Colors.indigo.shade700,
                onTap: () => widget.onNavigateTab(4),
              ),
              _exploreCard(
                context,
                title: 'Bible Academy',
                subtitle: 'Characters, maps & sermons',
                icon: Icons.school,
                color: Colors.deepPurple.shade600,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AcademyScreen(
                        api: widget.api,
                        onOpenChapter: widget.onOpenChapter,
                      ),
                    ),
                  );
                },
              ),
              _exploreCard(
                context,
                title: 'Community',
                subtitle: 'Study groups & fellowship',
                icon: Icons.groups,
                color: Colors.brown.shade600,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => CommunityScreen(
                        api: widget.api,
                        onChallengeUsers: () => widget.onNavigateTab(3),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDailyVerseCard(BuildContext context) {
    if (_loading) {
      return const Card(
        child: VerityraLoader(message: 'Loading Verse of the Day...'),
      );
    }
    if (_error != null || _dailyVerse == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Unable to load daily verse', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text('Please check your connection and try again.', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: _loadDaily,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final dv = _dailyVerse!;
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [VerityraTheme.navy, Color(0xFF2B4270)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'VERSE OF THE DAY',
                style: TextStyle(
                  color: VerityraTheme.gold,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  dv['theme'] ?? '',
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '"${dv['text'] ?? ''}"',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${dv['reference']} • ${dv['version_name']}',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((dv['devotional'] as String?)?.isNotEmpty == true) ...[
                  const Text('DAILY DEVOTIONAL', style: TextStyle(color: VerityraTheme.gold, fontSize: 10.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(dv['devotional'] as String, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35)),
                  const SizedBox(height: 8),
                ],
                const Text('REFLECTION', style: TextStyle(color: VerityraTheme.gold, fontSize: 10.5, fontWeight: FontWeight.bold)),
                const SizedBox(height: 3),
                Text(
                  dv['reflection'] ?? '',
                  style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35),
                ),
                const SizedBox(height: 8),
                Text(
                  'Prayer: ${dv['prayer_point'] ?? ''}',
                  style: const TextStyle(color: VerityraTheme.gold, fontSize: 12.5, fontStyle: FontStyle.italic),
                ),
                if ((dv['daily_confession'] as String?)?.isNotEmpty == true) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Confession: ${dv['daily_confession']}',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ],
                if ((dv['practical_action'] as String?)?.isNotEmpty == true) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Today’s Action: ${dv['practical_action']}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: () {
                  final text = 'VERSE OF THE DAY — ${dv['reference']} (${dv['version_name']})\n'
                      '"${dv['text'] ?? ''}"\n\n'
                      'Devotional: ${dv['devotional'] ?? ''}\n'
                      'Reflection: ${dv['reflection'] ?? ''}\n'
                      'Prayer: ${dv['prayer_point'] ?? ''}\n'
                      'Confession: ${dv['daily_confession'] ?? ''}\n\n'
                      'Shared via Verityra Bible';
                  SharePlus.instance.share(ShareParams(text: text));
                },
                icon: const Icon(Icons.share, color: Colors.white70, size: 18),
                label: const Text('Share Devotional', style: TextStyle(color: Colors.white70)),
              ),
              TextButton.icon(
                onPressed: () {
                  widget.onOpenChapter(dv['book_number'] as int, dv['chapter'] as int);
                },
                icon: const Icon(Icons.menu_book, color: VerityraTheme.gold, size: 18),
                label: const Text('Read in Context', style: TextStyle(color: VerityraTheme.gold)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statTile(BuildContext context, String value, String label, IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _exploreCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color, size: 20),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
