import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../data/units.dart';
import '../data/workout_store.dart' show LogSet;
import '../gym/gym_catalog.dart';
import 'ai_settings.dart';
import 'coach_ai.dart';

/// Speech to text with Whisper on Groq. Needs a key in Settings.
Future<String> transcribe(File audio, {http.Client? client}) async {
  final key = groqKey.value;
  if (key == null) throw const CoachUnavailable('Add a Groq key in Settings to use your voice.');
  final c = client ?? http.Client();
  final request = http.MultipartRequest('POST', Uri.parse('$groqBase/audio/transcriptions'))
    ..headers['Authorization'] = 'Bearer $key'
    ..fields['model'] = groqSpeechModel
    ..fields['language'] = 'en'
    ..fields['response_format'] = 'json'
    // Steers Whisper towards gym and Indian food words.
    ..fields['prompt'] =
        'Gym log: bench press 80 kilos for 8, drop set to 60 for 10. Food: roti, dal, paneer, curd.'
    ..files.add(await http.MultipartFile.fromPath('file', audio.path));
  final http.Response r;
  try {
    r = await http.Response.fromStream(await c.send(request).timeout(const Duration(seconds: 45)));
  } on TimeoutException {
    throw const CoachUnavailable('Groq took too long to hear that. Try again.');
  } catch (_) {
    throw const CoachUnavailable('No internet connection, so voice can’t work right now.');
  }
  throwIfFailed(r);
  final text = ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['text'] as String? ?? '').trim();
  if (text.isEmpty) throw const CoachUnavailable('Didn’t catch anything. Try again a bit closer.');
  return text;
}

/// Sets from a spoken log like "80 for 8, then 70 for 10, drop to 50 for 12".
/// Weights come back in kilograms. Empty when nothing usable was said.
Future<List<LogSet>> parseSpokenSets(String said, GymExercise exercise, {CoachAi? ai}) async {
  final unit = weightUnit.value;
  final perHand = exercise.perHand && !exercise.oneSided;
  final text = await (ai ?? CoachAi()).complete(
    fast: true,
    json: true,
    temperature: 0,
    system:
        'You turn a spoken gym log into sets. Reply with JSON only: '
        '{"sets":[{"weight":number or null,"unit":"kg" or "lb" or null,"reps":integer or null,'
        '"drop":boolean}]}.\n'
        'Rules: one object per set, in the order said. "3 sets of 10 at 60" is three sets. '
        '"drop to", "dropped to" or "then stripped to" right after a set is a drop set '
        '(drop true); everything else is drop false. Number words become numbers. '
        'If no unit is said, unit is null. Never invent sets that were not said.'
        '${perHand ? ' Weights for this exercise are per dumbbell.' : ''}',
    prompt: 'Exercise: ${exercise.name}\nSaid: "$said"',
  );
  final json = firstJsonObject(text);
  final list = json?['sets'];
  if (list is! List) return const [];
  return [
    for (final s in list)
      if (s is Map) ?_set(s, unit),
  ];
}

LogSet? _set(Map s, WeightUnit appUnit) {
  final w = s['weight'];
  final reps = s['reps'];
  final weight = w is num && w > 0 ? w.toDouble() : null;
  final r = reps is num && reps > 0 ? reps.round() : null;
  if (weight == null && r == null) return null;
  final unit = switch (s['unit']) {
    'lb' || 'lbs' || 'pounds' => WeightUnit.lb,
    'kg' || 'kgs' || 'kilos' => WeightUnit.kg,
    _ => appUnit,
  };
  return LogSet(
    weightKg: weight == null ? null : fromDisplayWeight(weight, unit),
    reps: r,
    drop: s['drop'] == true,
  );
}
