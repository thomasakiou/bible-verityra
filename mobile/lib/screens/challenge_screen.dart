import 'dart:async';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/verityra_loading.dart';

class ChallengeScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback? onPointsEarned;

  const ChallengeScreen({super.key, required this.api, this.onPointsEarned});

  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Categories with friendly labels
  final List<(String code, String label)> _categories = const [
    ('All', 'All'),
    ('WhoSaidIt', 'Who Said It?'),
    ('GuessBook', 'Guess the Book'),
    ('OT', 'Old Testament'),
    ('NT', 'New Testament'),
    ('Characters', 'Characters'),
    ('Verses', 'Verses'),
    ('General', 'General'),
  ];

  String _selectedCategory = 'All';
  bool _isTimed = false;
  Timer? _timer;
  int _secondsLeft = 15;

  List<dynamic> _questions = [];
  int _currentIndex = 0;
  int _score = 0;
  int _easyCorrect = 0;
  int _mediumCorrect = 0;
  int _hardCorrect = 0;
  int? _selectedOption;
  bool _loading = true;
  bool _finished = false;
  String? _submitMessage;
  List<dynamic> _newBadges = [];
  bool _isGuestMode = false;
  String? _quizNotice;

  // Multiplayer state
  String? _activeMatchCode;
  List<dynamic> _openMatches = [];
  bool _loadingMultiplayer = false;
  final TextEditingController _joinCodeCtrl = TextEditingController();

  // Progression & Leaderboard state
  Map<String, dynamic>? _progression;
  String _leaderboardScope = 'all';
  List<dynamic> _leaderboard = [];
  bool _loadingLeaderboard = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        if (_tabController.index == 1) _loadOpenMatches();
        if (_tabController.index == 2) _loadLeaderboard();
      }
    });
    _loadQuiz();
    _loadProgression();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tabController.dispose();
    _joinCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProgression() async {
    if (!widget.api.isAuthenticated) return;
    try {
      final prog = await widget.api.getProgression();
      if (mounted) setState(() => _progression = prog);
    } catch (_) {}
  }

  String _localLevelTitle(double pts) {
    if (pts >= 2000) return 'Lv.10 Bible Champion';
    if (pts >= 1500) return 'Lv.9 Elder in the Word';
    if (pts >= 1100) return 'Lv.8 Kingdom Ambassador';
    if (pts >= 800) return 'Lv.7 Faith Builder';
    if (pts >= 550) return 'Lv.6 Word Steward';
    if (pts >= 350) return 'Lv.5 Berean Scholar';
    if (pts >= 200) return 'Lv.4 Watchman';
    if (pts >= 100) return 'Lv.3 Disciple';
    if (pts >= 50) return 'Lv.2 Believer';
    return 'Lv.1 Seeker';
  }

  Future<void> _loadQuiz({List<dynamic>? customQuestions, String? matchCode}) async {
    _timer?.cancel();
    setState(() {
      _loading = true;
      _currentIndex = 0;
      _score = 0;
      _easyCorrect = 0;
      _mediumCorrect = 0;
      _hardCorrect = 0;
      _selectedOption = null;
      _finished = false;
      _submitMessage = null;
      _newBadges = [];
      _activeMatchCode = matchCode;
    });
    try {
      List<dynamic> qs;
      if (customQuestions != null) {
        qs = customQuestions;
      } else {
        final pack = await widget.api.getQuizPack(category: _selectedCategory, limit: 10);
        qs = pack['questions'] as List<dynamic>;
        _isGuestMode = pack['is_guest'] == true;
        _quizNotice = pack['message'] as String?;
      }
      if (mounted) {
        setState(() => _questions = qs);
        if (_isTimed && qs.isNotEmpty) _startQuestionTimer();
      }
    } catch (_) {
      if (mounted) setState(() => _questions = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startQuestionTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = 15);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        t.cancel();
        if (_selectedOption == null && !_finished) {
          setState(() => _selectedOption = -1); // Time up
        }
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _selectOption(int index) {
    if (_selectedOption != null) return;
    _timer?.cancel();
    final q = _questions[_currentIndex];
    final correct = q['correct_index'] as int;
    final diff = (q['difficulty'] as String? ?? 'medium').toLowerCase();
    setState(() {
      _selectedOption = index;
      if (index == correct) {
        _score++;
        if (diff == 'easy') {
          _easyCorrect++;
        } else if (diff == 'hard') {
          _hardCorrect++;
        } else {
          _mediumCorrect++;
        }
      }
    });
  }

  Future<void> _nextQuestion() async {
    if (_currentIndex + 1 < _questions.length) {
      setState(() {
        _currentIndex++;
        _selectedOption = null;
      });
      if (_isTimed) _startQuestionTimer();
    } else {
      _timer?.cancel();
      setState(() => _finished = true);
      if (_score > 0) {
        await widget.api.recordVersesLearned(_score);
      }
      final double earned = _isTimed
          ? (_score * 5.0)
          : (_easyCorrect * 1.0 + _mediumCorrect * 1.5 + _hardCorrect * 2.0);

      if (_activeMatchCode != null && widget.api.isAuthenticated) {
        try {
          final res = await widget.api.submitMultiplayerScore(_activeMatchCode!, _score);
          await widget.api.refreshMe();
          await _loadProgression();
          widget.onPointsEarned?.call();
          if (mounted) {
            setState(() {
              _submitMessage =
                  'Match $_activeMatchCode submitted! +${res['points_earned']} pts (Host: ${res['host_score'] ?? '-'} vs Guest: ${res['guest_score'] ?? '-'})';
            });
          }
          return;
        } catch (_) {}
      }

      if (widget.api.isAuthenticated) {
        try {
          final res = await widget.api.submitQuiz(
            _selectedCategory,
            _score,
            _questions.length,
            isTimed: _isTimed,
            easyCorrect: _easyCorrect,
            mediumCorrect: _mediumCorrect,
            hardCorrect: _hardCorrect,
          );
          await widget.api.refreshMe();
          await _loadProgression();
          widget.onPointsEarned?.call();
          if (mounted) {
            setState(() {
              _submitMessage = '+${res['points_earned']} points added to your profile!';
              _newBadges = (res['newly_earned_badges'] as List<dynamic>?) ?? [];
            });
          }
        } catch (_) {}
      } else if (earned > 0) {
        await widget.api.addLocalPoints(earned);
        widget.onPointsEarned?.call();
        if (mounted) {
          setState(() => _submitMessage = '+$earned points earned!');
        }
      }
    }
  }

  Future<void> _loadOpenMatches() async {
    setState(() => _loadingMultiplayer = true);
    try {
      final list = await widget.api.getOpenMatches();
      if (mounted) setState(() => _openMatches = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingMultiplayer = false);
    }
  }

  Future<void> _createMatch() async {
    if (!widget.api.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in on the Grow tab to host a multiplayer match.')));
      return;
    }
    try {
      final res = await widget.api.createMultiplayerMatch(_selectedCategory);
      final code = res['match']['match_code'] as String;
      final qs = res['questions'] as List<dynamic>;
      _tabController.animateTo(0);
      await _loadQuiz(customQuestions: qs, matchCode: code);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _joinMatch(String code) async {
    if (!widget.api.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in on the Grow tab to join a multiplayer match.')));
      return;
    }
    try {
      final res = await widget.api.joinMultiplayerMatch(code);
      final qs = res['questions'] as List<dynamic>;
      _tabController.animateTo(0);
      await _loadQuiz(customQuestions: qs, matchCode: res['match_code'] as String);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _loadLeaderboard() async {
    setState(() => _loadingLeaderboard = true);
    try {
      final res = await widget.api.getLeaderboard(_leaderboardScope);
      if (mounted) setState(() => _leaderboard = res['entries'] as List<dynamic>);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingLeaderboard = false);
    }
  }

  void _showSetChurchDialog() {
    if (!widget.api.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign in on the Grow tab to join a Church or Fellowship leaderboard.')));
      return;
    }
    final ctrl = TextEditingController(text: _progression?['church_name'] as String? ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Church / Fellowship Group'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Church or Fellowship Name', hintText: 'e.g. Grace Chapel Youth'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (ctrl.text.trim().length < 2) return;
              await widget.api.updateChurch(ctrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              await _loadProgression();
              await _loadLeaderboard();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.quiz, size: 18), text: 'Play'),
            Tab(icon: Icon(Icons.groups, size: 18), text: 'Multiplayer'),
            Tab(icon: Icon(Icons.leaderboard, size: 18), text: 'Leaderboard'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildPlayTab(),
              _buildMultiplayerTab(),
              _buildLeaderboardTab(),
            ],
          ),
        ),
      ],
    );
  }

  void _showScoringGuideDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Scoring & Levels Guide'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Untimed Quiz Points:', style: TextStyle(fontWeight: FontWeight.bold)),
              Text('• Easy question: 1 pt\n• Medium question: 1.5 pts\n• Hard question: 2 pts'),
              SizedBox(height: 10),
              Text('Timed Quiz Points (15s/question):', style: TextStyle(fontWeight: FontWeight.bold)),
              Text('• Any difficulty: 5 pts per correct answer'),
              SizedBox(height: 10),
              Text('10 Progression Levels:', style: TextStyle(fontWeight: FontWeight.bold)),
              Text(
                '• Level 1 — Seeker (0–49 pts)\n'
                '• Level 2 — Believer (50–99 pts)\n'
                '• Level 3 — Disciple (100–199 pts)\n'
                '• Level 4 — Watchman (200–349 pts)\n'
                '• Level 5 — Berean Scholar (350–549 pts)\n'
                '• Level 6 — Word Steward (550–799 pts)\n'
                '• Level 7 — Faith Builder (800–1,099 pts)\n'
                '• Level 8 — Kingdom Ambassador (1,100–1,499 pts)\n'
                '• Level 9 — Elder in the Word (1,500–1,999 pts)\n'
                '• Level 10 — Bible Champion (2,000+ pts)',
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it')),
        ],
      ),
    );
  }

  Widget _buildPlayTab() {
    final pts = widget.api.totalPoints;
    final ptsStr = widget.api.formattedPoints;
    final lvl = _progression?['level'] as Map<String, dynamic>?;
    final lvlText = lvl != null ? 'Lv.${lvl['level']} ${lvl['title']}' : _localLevelTitle(pts);
    final badges = (_progression?['badges'] as List<dynamic>?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.military_tech, color: VerityraTheme.gold, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lvlText, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text('$ptsStr pts • ${badges.length} badge(s)', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.help_outline, size: 20),
                  tooltip: 'Scoring & Levels Guide',
                  onPressed: _showScoringGuideDialog,
                ),
                Row(
                  children: [
                    const Text('Timed', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    Switch(
                      value: _isTimed,
                      onChanged: (v) {
                        setState(() => _isTimed = v);
                        _loadQuiz();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_isGuestMode && _quizNotice != null)
          Card(
            color: Colors.amber.withValues(alpha: 0.14),
            margin: const EdgeInsets.only(top: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Colors.amber),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(_quizNotice!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500)),
                  ),
                ],
              ),
            ),
          ),
        if (_activeMatchCode != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Chip(
              avatar: const Icon(Icons.sports_esports, size: 16),
              label: Text('Multiplayer Match: $_activeMatchCode'),
            ),
          ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _categories
                .map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c.$2),
                      selected: _selectedCategory == c.$1,
                      onSelected: (_) {
                        setState(() => _selectedCategory = c.$1);
                        _loadQuiz();
                      },
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 14),
        if (_loading)
          const VerityraLoader(message: 'Preparing Bible Challenge...')
        else if (_questions.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Text('No quiz questions loaded.'),
                  const SizedBox(height: 8),
                  ElevatedButton(onPressed: () => _loadQuiz(), child: const Text('Retry')),
                ],
              ),
            ),
          )
        else if (_finished)
          _buildResultCard()
        else
          _buildQuestionCard(),
      ],
    );
  }

  Widget _buildQuestionCard() {
    final q = _questions[_currentIndex];
    final options = (q['options'] as List<dynamic>).cast<String>();
    final correct = q['correct_index'] as int;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Question ${_currentIndex + 1} of ${_questions.length}', style: const TextStyle(fontWeight: FontWeight.w600, color: VerityraTheme.gold)),
                Row(
                  children: [
                    Text('Score: $_score', style: const TextStyle(fontWeight: FontWeight.bold)),
                    IconButton(
                      icon: const Icon(Icons.share, size: 18),
                      tooltip: 'Share Quiz Question',
                      onPressed: () {
                        final shareText = 'Bible Quiz Challenge (${q['category']}):\n'
                            '${q['question']}\n'
                            'A) ${options[0]}\nB) ${options[1]}\nC) ${options[2]}\nD) ${options[3]}\n\n'
                            'Can you answer this? Try Verityra Bible!';
                        SharePlus.instance.share(ShareParams(text: shareText));
                      },
                    ),
                  ],
                ),
              ],
            ),
            if (_isTimed) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.timer, size: 16, color: Colors.deepOrange),
                  const SizedBox(width: 6),
                  Expanded(
                    child: LinearProgressIndicator(
                      value: _secondsLeft / 15,
                      color: _secondsLeft <= 5 ? Colors.red : VerityraTheme.gold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${_secondsLeft}s', style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Text(q['question'] as String, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, height: 1.35)),
            const SizedBox(height: 16),
            ...List.generate(options.length, (i) {
              Color? tileColor;
              if (_selectedOption != null) {
                if (i == correct) {
                  tileColor = Colors.green.withValues(alpha: 0.15);
                } else if (i == _selectedOption) {
                  tileColor = Colors.red.withValues(alpha: 0.15);
                }
              }
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: tileColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _selectedOption == i ? VerityraTheme.navy : Colors.grey.shade300,
                  ),
                ),
                child: ListTile(
                  title: Text(options[i]),
                  onTap: () => _selectOption(i),
                ),
              );
            }),
            if (_selectedOption != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: VerityraTheme.navy.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_selectedOption == -1)
                      const Text('Time is up!', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                    Text('Reference: ${q['reference']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(q['explanation'] as String, style: const TextStyle(fontSize: 13.5)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _nextQuestion,
                  child: Text(_currentIndex + 1 < _questions.length ? 'Next Question' : 'Finish Challenge'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.emoji_events, size: 56, color: VerityraTheme.gold),
            const SizedBox(height: 12),
            const Text('Challenge Complete!', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('You scored $_score out of ${_questions.length}', style: const TextStyle(fontSize: 16)),
            if (_submitMessage != null) ...[
              const SizedBox(height: 8),
              Text(_submitMessage!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
            ],
            if (_newBadges.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('New Badges Earned!', style: TextStyle(fontWeight: FontWeight.bold, color: VerityraTheme.gold)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: _newBadges
                    .map((b) => Chip(
                          avatar: const Icon(Icons.workspace_premium, size: 16, color: VerityraTheme.gold),
                          label: Text(b['badge_name'] as String),
                        ))
                    .toList(),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    SharePlus.instance.share(
                      ShareParams(
                        text: 'I just scored $_score/${_questions.length} in the Verityra Bible Challenge! Think you can beat my score? Join me on Verityra Bible!',
                      ),
                    );
                  },
                  icon: const Icon(Icons.share),
                  label: const Text('Share'),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: () => _loadQuiz(),
                  icon: const Icon(Icons.replay),
                  label: const Text('Play Again'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMultiplayerTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Multiplayer Bible Competition', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(
                  'Create a 5-question match and share the code with a friend or church member, or join an open match below.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _createMatch,
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text('Create Multiplayer Match'),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _joinCodeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          hintText: 'Enter 6-char match code',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        if (_joinCodeCtrl.text.trim().isNotEmpty) {
                          _joinMatch(_joinCodeCtrl.text);
                        }
                      },
                      child: const Text('Join'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Open Matches', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            IconButton(icon: const Icon(Icons.refresh), onPressed: _loadOpenMatches),
          ],
        ),
        if (_loadingMultiplayer)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
        else if (_openMatches.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No open matches yet. Create one above!')))
        else
          ..._openMatches.map((m) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.sports_esports, color: VerityraTheme.gold),
                  title: Text('Code: ${m['match_code']} • ${m['host_name']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('Category: ${m['category']}${m['host_church'] != null ? ' • ${m['host_church']}' : ''}'),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      if (m['is_host'] == true)
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          tooltip: 'Delete match',
                          onPressed: () async {
                            await widget.api.deleteMultiplayerMatch(m['match_code'] as String);
                            _loadOpenMatches();
                          },
                        ),
                      FilledButton(
                        onPressed: () => _joinMatch(m['match_code'] as String),
                        child: const Text('Play'),
                      ),
                    ],
                  ),
                ),
              )),
      ],
    );
  }

  Widget _buildLeaderboardTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'all', label: Text('All-Time')),
                    ButtonSegment(value: 'weekly', label: Text('Weekly')),
                    ButtonSegment(value: 'church', label: Text('Church')),
                  ],
                  selected: {_leaderboardScope},
                  onSelectionChanged: (s) {
                    setState(() => _leaderboardScope = s.first);
                    _loadLeaderboard();
                  },
                ),
              ),
              IconButton(
                icon: const Icon(Icons.church),
                tooltip: 'Set Church / Fellowship',
                onPressed: _showSetChurchDialog,
              ),
            ],
          ),
        ),
        Expanded(
          child: _loadingLeaderboard
              ? const Center(child: CircularProgressIndicator())
              : _leaderboard.isEmpty
                  ? const Center(child: Text('No leaderboard entries yet.'))
                  : RefreshIndicator(
                      onRefresh: _loadLeaderboard,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _leaderboard.length,
                        itemBuilder: (_, i) {
                          final e = _leaderboard[i];
                          final rank = e['rank'] as int;
                          final isChurch = _leaderboardScope == 'church';
                          final title = isChurch ? e['church_name'] as String : e['display_name'] as String;
                          final subtitle = isChurch
                              ? '${e['member_count']} member(s)'
                              : '${e['level']?['title'] ?? 'Seeker'}${e['church_name'] != null ? ' • ${e['church_name']}' : ''}';
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: rank == 1
                                    ? VerityraTheme.gold
                                    : rank == 2
                                        ? Colors.grey.shade400
                                        : rank == 3
                                            ? Colors.brown.shade300
                                            : VerityraTheme.navy.withValues(alpha: 0.12),
                                child: Text('#$rank', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              ),
                              title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(subtitle),
                              trailing: Text('${e['score_value']} pts', style: const TextStyle(fontWeight: FontWeight.bold, color: VerityraTheme.navy)),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}
