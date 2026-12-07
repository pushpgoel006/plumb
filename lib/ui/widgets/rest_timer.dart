import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

const _prefsKey = 'rest_seconds';

/// Default rest between sets, in seconds. Set in Settings.
final restSeconds = ValueNotifier<int>(90);

/// Rest lengths offered in Settings.
const restChoices = [60, 90, 120, 180];

Future<void> loadRestSeconds() async {
  final prefs = await SharedPreferences.getInstance();
  restSeconds.value = prefs.getInt(_prefsKey) ?? 90;
}

Future<void> setRestSeconds(int seconds) async {
  restSeconds.value = seconds;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt(_prefsKey, seconds);
}

/// "1:30".
String restText(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// Counts down the rest after a set. Vibrates when the rest is over.
class RestTimer extends ChangeNotifier {
  Timer? _tick;
  DateTime? _endsAt;
  int _total = 0;

  bool get running => _endsAt != null;

  /// Seconds left, never below zero.
  int get remaining {
    final end = _endsAt;
    if (end == null) return 0;
    final ms = end.difference(DateTime.now()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  /// 0 at the start of the rest, 1 at the end.
  double get progress => _total == 0 ? 0 : 1 - remaining / _total;

  void start([int? seconds]) {
    _total = seconds ?? restSeconds.value;
    _endsAt = DateTime.now().add(Duration(seconds: _total));
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
    notifyListeners();
  }

  /// Longer or shorter by [seconds]; ends the rest if it runs out.
  void add(int seconds) {
    final end = _endsAt;
    if (end == null) return;
    _endsAt = end.add(Duration(seconds: seconds));
    _total = (_total + seconds).clamp(1, 3600);
    if (remaining <= 0) {
      stop();
    } else {
      notifyListeners();
    }
  }

  void stop() {
    _tick?.cancel();
    _tick = null;
    _endsAt = null;
    notifyListeners();
  }

  void _onTick() {
    if (remaining > 0) {
      notifyListeners();
      return;
    }
    stop();
    HapticFeedback.heavyImpact();
    Future.delayed(const Duration(milliseconds: 300), HapticFeedback.heavyImpact);
    SystemSound.play(SystemSoundType.alert);
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }
}

/// Dark bar at the bottom of the workout while resting: time left, −15 s,
/// +15 s and skip.
class RestTimerBar extends StatelessWidget {
  const RestTimerBar({super.key, required this.timer});
  final RestTimer timer;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        if (!timer.running) return const SizedBox.shrink();
        Widget adjust(String label, int by) => TextButton(
          onPressed: () => timer.add(by),
          style: TextButton.styleFrom(
            foregroundColor: Palette.chalk,
            minimumSize: const Size(52, 44),
          ),
          child: Text(label, style: AppType.bodyStrong.copyWith(color: Palette.chalk)),
        );
        return SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.m),
          child: Semantics(
            liveRegion: true,
            label: 'Resting, ${timer.remaining} seconds left',
            child: Container(
              height: 64,
              padding: const EdgeInsets.only(left: Space.l, right: Space.xs),
              decoration: BoxDecoration(
                color: Palette.slate,
                borderRadius: BorderRadius.circular(Radii.control),
                boxShadow: Shadows.lifted,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(
                      value: timer.progress,
                      strokeWidth: 3,
                      color: Palette.accent,
                      backgroundColor: Palette.slateRaised,
                    ),
                  ),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Rest', style: AppType.small.copyWith(color: Palette.rule)),
                        Text(
                          restText(timer.remaining),
                          style: AppType.figure.copyWith(color: Palette.chalk),
                        ),
                      ],
                    ),
                  ),
                  adjust('−15', -15),
                  adjust('+15', 15),
                  IconButton(
                    onPressed: timer.stop,
                    tooltip: 'Skip rest',
                    icon: const Icon(Icons.skip_next_rounded, color: Palette.chalk),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
