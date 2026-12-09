import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ai/ai_settings.dart';
import '../../ai/coach_ai.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'soft_card.dart';

/// Settings card for the Groq API key: paste, test, remove. The key is kept
/// in Android's encrypted storage and only ever sent to Groq.
class AiKeyCard extends StatefulWidget {
  const AiKeyCard({super.key});

  @override
  State<AiKeyCard> createState() => _AiKeyCardState();
}

class _AiKeyCardState extends State<AiKeyCard> {
  final _field = TextEditingController();
  bool _busy = false;
  bool _show = false;

  /// After a test: null (not tested), '' (works) or the problem.
  String? _result;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      _snack('Nothing to paste. Copy the key from console.groq.com first.');
      return;
    }
    _field.text = text;
    await _save();
  }

  Future<void> _save() async {
    final key = _field.text.trim();
    if (key.isEmpty) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    final problem = await testGroqKey(key);
    if (!mounted) return;
    if (problem == null) {
      await setGroqKey(key);
      _field.clear();
    }
    setState(() {
      _busy = false;
      _result = problem ?? '';
    });
  }

  Future<void> _test() async {
    final key = groqKey.value;
    if (key == null) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    final problem = await testGroqKey(key);
    if (mounted) {
      setState(() {
        _busy = false;
        _result = problem ?? '';
      });
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove the Groq key?'),
        content: const Text(
          'AI features go back to the model on your PC, which needs the phone on USB.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    await setGroqKey(null);
    if (mounted) setState(() => _result = null);
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: ValueListenableBuilder<String?>(
        valueListenable: groqKey,
        builder: (context, key, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: Palette.accent2),
                const SizedBox(width: Space.s),
                Expanded(child: Text('AI', style: AppType.heading)),
                if (_busy)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Palette.accent),
                  ),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(
              key == null
                  ? 'Paste a free Groq API key to use the coach, reports, plans, voice logging '
                        'and meal descriptions anywhere. Without one, AI runs on your PC over USB.'
                  : 'Using GPT-OSS on Groq. When you use an AI feature, a summary of your '
                        'training and diet (and voice clips, for voice logging) goes to Groq. '
                        'Never your photos.',
              style: AppType.small,
            ),
            const SizedBox(height: Space.m),
            if (key == null) ...[
              TextField(
                controller: _field,
                obscureText: !_show,
                autocorrect: false,
                enableSuggestions: false,
                style: AppType.bodyStrong,
                decoration: InputDecoration(
                  hintText: 'gsk_…',
                  filled: true,
                  fillColor: Palette.chalk,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Radii.inner),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _show = !_show),
                    tooltip: _show ? 'Hide key' : 'Show key',
                    icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  ),
                ),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: Space.s),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _paste,
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      label: const Text('Paste key'),
                    ),
                  ),
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : _save,
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.s),
              Text(
                'Get one at console.groq.com → API Keys. It is stored encrypted on this phone '
                'and only sent to Groq.',
                style: AppType.small.copyWith(fontSize: 12),
              ),
            ] else
              Row(
                children: [
                  Icon(Icons.key_rounded, size: 18, color: Palette.graphite),
                  const SizedBox(width: Space.s),
                  Expanded(child: Text(maskedKey(key), style: AppType.bodyStrong)),
                  TextButton(onPressed: _busy ? null : _test, child: const Text('Test')),
                  TextButton(onPressed: _busy ? null : _remove, child: const Text('Remove')),
                ],
              ),
            if (_result != null) ...[
              const SizedBox(height: Space.s),
              Row(
                children: [
                  Icon(
                    _result!.isEmpty ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                    size: 18,
                    color: _result!.isEmpty ? const Color(0xFF3FA66B) : Palette.fault,
                  ),
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: Text(
                      _result!.isEmpty ? 'Connected. AI is ready.' : _result!,
                      style: AppType.small,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
