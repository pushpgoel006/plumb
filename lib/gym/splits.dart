import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'suggestion.dart' show DaySplit;

/// How "What should I train today?" chooses the day. Set in Settings.
enum TrainingSplit {
  /// Whatever is most recovered right now.
  auto('Auto', 'Whatever is most recovered right now', []),
  ppl('Push / pull / legs', 'Push, then pull, then legs, then repeat', [
    DaySplit.push,
    DaySplit.pull,
    DaySplit.legs,
  ]),
  upperLower('Upper / lower', 'Upper body and lower body in turn', [
    DaySplit.upper,
    DaySplit.lower,
  ]),
  bodyPart('Body part', 'Chest, back, legs, shoulders, arms', [
    DaySplit.chest,
    DaySplit.back,
    DaySplit.legs,
    DaySplit.shoulders,
    DaySplit.arms,
  ]),
  pairs('Muscle pairs', 'Chest and triceps, back and biceps, shoulders and abs, legs and abs', [
    DaySplit.chestTriceps,
    DaySplit.backBiceps,
    DaySplit.shouldersAbs,
    DaySplit.legsAbs,
  ]),

  /// Your saved routines, in the order they are listed.
  routines('My routines', 'Your saved routines in order', []);

  const TrainingSplit(this.label, this.description, this.days);
  final String label;
  final String description;

  /// The days in order; empty for [auto] and [routines].
  final List<DaySplit> days;
}

const _prefsKey = 'training_split';

final trainingSplit = ValueNotifier<TrainingSplit>(TrainingSplit.auto);

Future<void> loadTrainingSplit() async {
  final prefs = await SharedPreferences.getInstance();
  final name = prefs.getString(_prefsKey);
  trainingSplit.value = TrainingSplit.values.firstWhere(
    (s) => s.name == name,
    orElse: () => TrainingSplit.auto,
  );
}

Future<void> setTrainingSplit(TrainingSplit split) async {
  trainingSplit.value = split;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_prefsKey, split.name);
}
