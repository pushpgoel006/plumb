import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../ai/coach_ai.dart';
import '../../ai/voice.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Records the user speaking and returns what Whisper heard, or null when
/// they cancel. [example] shows what to say.
Future<String?> listenForText(BuildContext context, {required String example}) {
  return showModalBottomSheet<String>(
    context: context,
    isDismissible: false,
    backgroundColor: Palette.chalk,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
    ),
    builder: (_) => _VoiceSheet(example: example),
  );
}

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet({required this.example});
  final String example;

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

enum _Stage { starting, listening, hearing, failed }

class _VoiceSheetState extends State<_VoiceSheet> {
  final _recorder = AudioRecorder();
  _Stage _stage = _Stage.starting;
  String _problem = '';
  String? _path;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _recorder.dispose();
    final path = _path;
    if (path != null) File(path).delete().ignore();
    super.dispose();
  }

  Future<void> _start() async {
    if (!await _recorder.hasPermission()) {
      return _fail('Plumb needs the microphone for this. Allow it in the phone’s settings.');
    }
    final dir = await getTemporaryDirectory();
    _path = p.join(dir.path, 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a');
    // Small and clear: Whisper only needs 16 kHz mono speech.
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, sampleRate: 16000, numChannels: 1),
      path: _path!,
    );
    if (mounted) setState(() => _stage = _Stage.listening);
  }

  Future<void> _stop() async {
    final path = await _recorder.stop();
    if (!mounted) return;
    if (path == null) return _fail('Nothing was recorded. Try again.');
    setState(() => _stage = _Stage.hearing);
    try {
      final text = await transcribe(File(path));
      if (mounted) Navigator.of(context).pop(text);
    } on CoachUnavailable catch (e) {
      _fail(e.message);
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _stage = _Stage.failed;
      _problem = message;
    });
  }

  Future<void> _cancel() async {
    if (_stage == _Stage.listening) await _recorder.cancel();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final listening = _stage == _Stage.listening;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.l, Space.gutter, Space.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(switch (_stage) {
              _Stage.starting => 'Starting the microphone…',
              _Stage.listening => 'Listening',
              _Stage.hearing => 'Working out what you said…',
              _Stage.failed => 'That didn’t work',
            }, style: AppType.title),
            const SizedBox(height: Space.s),
            Text(
              _stage == _Stage.failed ? _problem : 'Say something like: ${widget.example}',
              style: AppType.small,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Space.xl),
            if (_stage == _Stage.hearing || _stage == _Stage.starting)
              SizedBox(
                width: 72,
                height: 72,
                child: CircularProgressIndicator(color: Palette.accent),
              )
            else if (listening)
              Semantics(
                button: true,
                label: 'Stop and use this',
                child: GestureDetector(
                  onTap: _stop,
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
                    child: Icon(Icons.stop_rounded, size: 40, color: Palette.onAccent),
                  ),
                ),
              ),
            if (listening) ...[
              const SizedBox(height: Space.s),
              Text('Tap to stop', style: AppType.small),
            ],
            const SizedBox(height: Space.l),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: _cancel, child: const Text('Cancel')),
                ),
                if (_stage == _Stage.failed) ...[
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        setState(() => _stage = _Stage.starting);
                        _start();
                      },
                      child: const Text('Try again'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
