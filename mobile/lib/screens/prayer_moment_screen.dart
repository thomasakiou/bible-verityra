import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../services/api_service.dart';
import '../services/prayer_notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/verityra_loading.dart';

class PrayerMomentScreen extends StatefulWidget {
  final ApiService api;
  final String slot;
  final String activeVersion;
  final void Function(int bookNumber, int chapter) onOpenChapter;
  final VoidCallback onCompleted;

  const PrayerMomentScreen({
    super.key,
    required this.api,
    required this.slot,
    required this.activeVersion,
    required this.onOpenChapter,
    required this.onCompleted,
  });

  @override
  State<PrayerMomentScreen> createState() => _PrayerMomentScreenState();
}

class _PrayerMomentScreenState extends State<PrayerMomentScreen> {
  Map<String, dynamic>? _moment;
  bool _loading = true;
  late final DateTime _localNow;
  final FlutterTts _tts = FlutterTts();
  bool _isSpeaking = false;
  String _voiceGender = 'woman';

  @override
  void initState() {
    super.initState();
    _localNow = DateTime.now();
    _tts.setSpeechRate(0.47);
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _isSpeaking = false);
    });
    _tts.setErrorHandler((_) {
      if (mounted) setState(() => _isSpeaking = false);
    });
    _loadPrayerMoment();
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  Future<void> _togglePrayerAudio() async {
    if (_isSpeaking) {
      await _tts.stop();
      if (mounted) setState(() => _isSpeaking = false);
      return;
    }
    if (_moment == null) return;
    await _tts.setPitch(_voiceGender == 'man' ? 0.80 : 1.16);
    final script = '${_moment!['reference']}. ${_moment!['verse_text']}. Prayer: ${_moment!['prayer']}';
    setState(() => _isSpeaking = true);
    await _tts.speak(script);
  }

  Future<void> _loadPrayerMoment() async {
    try {
      final data = await widget.api.getPrayerMoment(
        slot: widget.slot,
        localNow: _localNow,
        versionCode: widget.activeVersion,
      );
      if (mounted) {
        setState(() {
          _moment = data;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _moment = _offlineFallback();
          _loading = false;
        });
      }
    }
  }

  Map<String, dynamic> _offlineFallback() {
    const months = [
      '', 'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    final mName = months[_localNow.month];
    if (_localNow.day == 1 && widget.slot == 'morning') {
      return {
        'title': 'New Month & New Morning ($mName 1)',
        'theme': 'New Mercies for a New Month',
        'reference': 'Lamentations 3:22-23',
        'verse_text': "It is of the LORD'S mercies that we are not consumed, because his compassions fail not. They are new every morning: great is thy faithfulness.",
        'prayer': 'Heavenly Father, thank You for bringing me into the morning of $mName 1st. Your mercies are new every morning. I commit this new month and today into Your hands. Lead me in wisdom and peace in Jesus’ name. Amen.',
        'book_number': 25,
        'chapter': 3,
      };
    }
    final label = widget.slot == 'morning'
        ? 'Morning Prayer'
        : widget.slot == 'noon'
            ? 'Midday Prayer'
            : 'Evening Prayer';
    return {
      'title': '$label • $mName ${_localNow.day}',
      'theme': 'Walking with God Today',
      'reference': 'Psalm 121:1-2',
      'verse_text': 'I will lift up mine eyes unto the hills, from whence cometh my help. My help cometh from the LORD, which made heaven and earth.',
      'prayer': 'Lord, thank You for Your presence in this ${widget.slot} hour. Strengthen my heart, guide my steps, and fill me with Your peace today. Amen.',
      'book_number': 19,
      'chapter': 121,
    };
  }

  String _slotBadge() {
    switch (widget.slot) {
      case 'morning':
        return 'MORNING PRAYER • 7:00 AM';
      case 'noon':
        return 'NOON PRAYER • 12:00 PM';
      default:
        return 'EVENING PRAYER • 8:00 PM';
    }
  }

  @override
  Widget build(BuildContext context) {
    final nextSlot = PrayerNotificationService.nextPrayerLabel(widget.slot);
    final tzLabel = _localNow.timeZoneName;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Prayer & Scripture'),
        actions: [
          if (_moment != null)
            IconButton(
              icon: Icon(_voiceGender == 'man' ? Icons.man_rounded : Icons.woman_rounded),
              tooltip: _voiceGender == 'man' ? 'Switch to Woman Voice' : 'Switch to Man Voice',
              onPressed: () async {
                setState(() => _voiceGender = _voiceGender == 'man' ? 'woman' : 'man');
                if (_isSpeaking) {
                  await _tts.stop();
                  if (mounted) setState(() => _isSpeaking = false);
                  await _togglePrayerAudio();
                }
              },
            ),
          if (_moment != null)
            IconButton(
              icon: Icon(_isSpeaking ? Icons.stop_circle_rounded : Icons.headphones_rounded),
              tooltip: _isSpeaking ? 'Stop Audio' : 'Listen to Prayer',
              onPressed: _togglePrayerAudio,
            ),
        ],
      ),
      body: _loading
          ? const VerityraLoader(message: 'Preparing Prayer & Scripture...')
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [VerityraTheme.navy, Color(0xFF2B4270)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _slotBadge(),
                        style: const TextStyle(
                          color: VerityraTheme.gold,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _moment!['title'] as String,
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_moment!['theme']} • Local time ($tzLabel)',
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TODAY’S SCRIPTURE',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: VerityraTheme.gold, letterSpacing: 1),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '"${_moment!['verse_text']}"',
                          style: const TextStyle(fontSize: 16.5, height: 1.5, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${_moment!['reference']}',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: VerityraTheme.navy),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PRAYER FOR THIS HOUR',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: VerityraTheme.gold, letterSpacing: 1),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _moment!['prayer'] as String,
                          style: const TextStyle(fontSize: 15.5, height: 1.55),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Next prayer alert scheduled for $nextSlot',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          final bn = _moment!['book_number'] as int;
                          final ch = _moment!['chapter'] as int;
                          Navigator.pop(context);
                          widget.onOpenChapter(bn, ch);
                        },
                        icon: const Icon(Icons.menu_book),
                        label: const Text('Read Chapter'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          await widget.api.addLocalPoints(10);
                          widget.onCompleted();
                          if (context.mounted) Navigator.pop(context);
                        },
                        icon: const Icon(Icons.check),
                        label: const Text('Amen'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
