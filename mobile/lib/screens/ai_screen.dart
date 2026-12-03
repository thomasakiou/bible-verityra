import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/verityra_loading.dart';

class AiScreen extends StatefulWidget {
  final ApiService api;
  final String activeVersion;
  final void Function(int bookNumber, int chapter) onOpenChapter;

  const AiScreen({
    super.key,
    required this.api,
    required this.activeVersion,
    required this.onOpenChapter,
  });

  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends State<AiScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _response;
  String? _error;

  final List<String> _suggestions = [
    'What does Romans 8:28 mean?',
    'What does the Bible teach about forgiveness?',
    'Explain grace and faith',
    'What does the Bible say about wisdom?',
  ];

  Future<void> _ask([String? preset]) async {
    final q = (preset ?? _controller.text).trim();
    if (q.length < 3) return;
    if (preset != null) _controller.text = preset;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.askBible(q, widget.activeVersion);
      if (mounted) setState(() => _response = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final supporting = (_response?['supporting_verses'] as List<dynamic>?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.psychology, color: VerityraTheme.gold),
                    SizedBox(width: 8),
                    Text('AI Bible Teacher', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Ask a biblical question or enter a verse reference (e.g. Romans 8:28). Answers are grounded directly in your Bible database.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _controller,
                  minLines: 1,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Ask the Bible...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.send),
                      onPressed: _loading ? null : () => _ask(),
                    ),
                  ),
                  onSubmitted: (_) => _ask(),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _suggestions
                      .map(
                        (s) => ActionChip(
                          label: Text(s, style: const TextStyle(fontSize: 12)),
                          onPressed: _loading ? null : () => _ask(s),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (_loading) const VerityraLoader(message: 'Searching Scripture...'),
        if (_error != null)
          Card(
            color: Colors.red.shade50,
            child: Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: const TextStyle(color: Colors.red))),
          ),
        if (_response != null && !_loading) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _response!['question'] ?? '',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const Divider(height: 20),
                  Text(
                    _response!['answer'] ?? '',
                    style: const TextStyle(fontSize: 14.5, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
          if (supporting.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Supporting Scriptures', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 8),
            ...supporting.map(
              (v) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(v['reference'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, color: VerityraTheme.navy)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(v['text'] ?? '', style: const TextStyle(height: 1.35)),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => widget.onOpenChapter(v['book_number'] as int, v['chapter'] as int),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
