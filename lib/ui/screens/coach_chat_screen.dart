import 'package:flutter/material.dart';

import '../../ai/coach_ai.dart';
import '../../ai/training_snapshot.dart';
import '../../app.dart';
import '../../engine/exercise.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/coach_text.dart';

/// Chat with the AI coach. It only sees your own training data and only
/// talks about it. The model runs locally on your PC.
class CoachChatScreen extends StatefulWidget {
  const CoachChatScreen({super.key, this.exercise});

  /// Limit the conversation to one exercise; null means all of them.
  final ExerciseSpec? exercise;

  @override
  State<CoachChatScreen> createState() => _CoachChatScreenState();
}

class _CoachChatScreenState extends State<CoachChatScreen> {
  final _ai = CoachAi();
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _turns = <ChatTurn>[];

  TrainingSnapshot? _snapshot;
  bool _thinking = false;
  String? _error;

  static const _suggestions = [
    'What did I train this week?',
    'Which muscles am I missing?',
    'Am I getting stronger?',
    'What should I fix in my form?',
    'Plan my next workout',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_snapshot == null) _loadSnapshot();
  }

  Future<void> _loadSnapshot() async {
    final snap = await TrainingSnapshot.build(AppScope.storeOf(context), only: widget.exercise);
    if (mounted) setState(() => _snapshot = snap);
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final snap = _snapshot;
    final question = text.trim();
    if (snap == null || question.isEmpty || _thinking) return;
    _input.clear();
    setState(() {
      _turns.add(ChatTurn(fromUser: true, text: question));
      _thinking = true;
      _error = null;
    });
    _scrollToEnd();
    try {
      final answer = await _ai.reply(snap, _turns);
      if (!mounted) return;
      setState(() => _turns.add(ChatTurn(fromUser: false, text: answer)));
    } on CoachUnavailable catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _thinking = false);
      _scrollToEnd();
    }
  }

  /// Re-asks the last question after an error.
  void _retry() {
    final last = _turns.lastWhere((t) => t.fromUser);
    setState(() => _turns.removeLast());
    _send(last.text);
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: Motion.quick,
          curve: Curves.easeOut,
        );
      }
    });
  }

  String get _intro {
    final snap = _snapshot;
    if (snap == null) return 'Reading your training…';
    if (snap.isEmpty) {
      return 'There\'s nothing logged yet, so I have nothing to look at. Log a workout or count '
          'a set with the camera, then ask me about it.';
    }
    return 'I\'ve read your training log and camera sets. Ask me what you trained and when, '
        'which muscles you\'re missing, whether you\'re getting stronger, or what to fix.';
  }

  @override
  Widget build(BuildContext context) {
    final ready = _snapshot != null && !_snapshot!.isEmpty;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Coach', style: AppType.heading),
            Text(
              'Runs on $coachWhere. Only sees your training and diet.',
              style: AppType.small.copyWith(fontSize: 12),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.m, Space.gutter, Space.l),
              children: [
                _Bubble(text: _intro, fromUser: false),
                for (final t in _turns) _Bubble(text: t.text, fromUser: t.fromUser),
                if (_thinking) const _ThinkingBubble(),
                if (_error case final e?) _ErrorBubble(message: e, onRetry: _retry),
              ],
            ),
          ),
          if (ready && _turns.isEmpty)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                itemCount: _suggestions.length,
                separatorBuilder: (_, _) => const SizedBox(width: Space.s),
                itemBuilder: (context, i) => ActionChip(
                  label: Text(_suggestions[i], style: AppType.small.copyWith(color: Palette.slate)),
                  onPressed: () => _send(_suggestions[i]),
                  backgroundColor: Palette.surface,
                  side: BorderSide(color: Palette.rule),
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.m, Space.gutter, Space.m),
              child: Container(
                padding: const EdgeInsets.only(left: Space.xl, right: 6),
                decoration: BoxDecoration(
                  color: Palette.surface,
                  borderRadius: BorderRadius.circular(Radii.control),
                  boxShadow: Shadows.card,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        enabled: ready,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        style: AppType.body,
                        decoration: InputDecoration(
                          hintText: ready ? 'Ask about your training' : 'Log a workout first',
                          hintStyle: AppType.body.copyWith(color: Palette.graphite),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: ready && !_thinking ? () => _send(_input.text) : null,
                      tooltip: 'Send',
                      icon: const Icon(Icons.arrow_upward_rounded),
                      style: IconButton.styleFrom(
                        backgroundColor: Palette.accent,
                        foregroundColor: Palette.onAccent,
                        disabledBackgroundColor: Palette.rule,
                        minimumSize: const Size(48, 48),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.fromUser});
  final String text;
  final bool fromUser;

  @override
  Widget build(BuildContext context) {
    const r = Radius.circular(22);
    const tail = Radius.circular(6);
    return Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: Space.m),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        padding: const EdgeInsets.symmetric(horizontal: Space.l + 2, vertical: Space.m + 2),
        decoration: BoxDecoration(
          color: fromUser ? Palette.inset : Palette.surface,
          borderRadius: BorderRadius.only(
            topLeft: fromUser ? r : tail,
            topRight: fromUser ? tail : r,
            bottomLeft: r,
            bottomRight: r,
          ),
          boxShadow: fromUser ? null : Shadows.card,
        ),
        child: fromUser ? SelectableText(text, style: AppType.body) : CoachText(text),
      ),
    );
  }
}

class _ThinkingBubble extends StatelessWidget {
  const _ThinkingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: Space.m),
        padding: const EdgeInsets.symmetric(horizontal: Space.l + 2, vertical: Space.m + 2),
        decoration: BoxDecoration(
          color: Palette.surface,
          borderRadius: BorderRadius.circular(22),
          boxShadow: Shadows.card,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Palette.accent),
            ),
            const SizedBox(width: Space.m),
            Text('Looking at your sets…', style: AppType.small),
          ],
        ),
      ),
    );
  }
}

class _ErrorBubble extends StatelessWidget {
  const _ErrorBubble({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: Space.m),
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.s),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(Radii.inner),
        border: Border(left: BorderSide(color: Palette.fault, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: AppType.body),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: onRetry, child: const Text('Try again')),
          ),
        ],
      ),
    );
  }
}
