import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'training_snapshot.dart';

/// Where the open-weight model runs: Ollama on your PC.
///
/// With the phone on USB, `adb reverse tcp:11434 tcp:11434` makes the PC's
/// Ollama reachable at 127.0.0.1 on the phone. Over Wi-Fi, start Ollama with
/// OLLAMA_HOST=0.0.0.0 and build with `--dart-define=COACH_URL=http://PC_IP:11434`.
const coachUrl = String.fromEnvironment('COACH_URL', defaultValue: 'http://127.0.0.1:11434');

/// Which local model to use. Override with `--dart-define=COACH_MODEL=name`.
const coachModel = String.fromEnvironment(
  'COACH_MODEL',
  defaultValue: 'qwen2.5:3b-instruct-q4_K_M',
);

/// Short, readable name for the UI.
String get coachModelLabel {
  final base = coachModel.split(':').first;
  return switch (base) {
    'qwen2.5' => 'Qwen 2.5',
    'llama3.2' => 'Llama 3.2',
    'gemma3' => 'Gemma 3',
    'gemma2' => 'Gemma 2',
    'phi3.5' => 'Phi 3.5',
    _ => base,
  };
}

class CoachUnavailable implements Exception {
  const CoachUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

class ChatTurn {
  const ChatTurn({required this.fromUser, required this.text});
  final bool fromUser;
  final String text;
}

/// Talks to a free, open-weight model running locally in Ollama. Nothing is
/// sent to a cloud service, and no API key is involved.
class CoachAi {
  CoachAi({http.Client? client}) : _http = client ?? http.Client();

  final http.Client _http;

  /// CPU-only PCs can take a while, especially on the first request while the
  /// model loads into memory.
  static const _timeout = Duration(seconds: 180);

  static String _system(TrainingSnapshot snapshot) =>
      'You are the coach inside Plumb, a workout app. The user logs gym exercises (with weight '
      'and reps when they enter them) and counts some exercises with the phone camera, which '
      'also checks their form.\n'
      'Rules:\n'
      '- Base every answer only on the TRAINING DATA below. Use its real numbers and dates. '
      'Never invent exercises, sets, reps, weights, dates, angles or scores. Use the totals '
      'given; do not add numbers up yourself.\n'
      '- For food questions use diet: daily_targets and days_most_recent_first (calories and '
      'protein per day; logged false means nothing was logged that day). Give general, '
      'sensible food ideas only; never a medical diet.\n'
      '- When asked what they did or when, answer from training_days_most_recent_first, which '
      'lists each day, its day_type (for example "Chest and triceps day") and its exercises.\n'
      '- If the data does not contain what is asked, say so and suggest logging it.\n'
      '- Only talk about the user\'s training and diet: what they did and ate, progress, '
      'muscles trained or missed, technique and form problems, and what to do next. For '
      'anything else, reply with one sentence saying you can only help with their training '
      'and diet in Plumb.\n'
      '- Do not diagnose injuries. If they mention pain, tell them to stop and see a professional.\n'
      '- Answer in under 90 words, in plain language, with no headings.\n\n'
      'TRAINING DATA:\n${snapshot.json}';

  /// True when the local model server answers.
  Future<bool> isAvailable() async {
    try {
      final r = await _http
          .get(Uri.parse('$coachUrl/api/version'))
          .timeout(const Duration(seconds: 3));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// A chat reply, given the conversation so far (oldest first, ending with the user).
  Future<String> reply(TrainingSnapshot snapshot, List<ChatTurn> history) => _chat([
    {'role': 'system', 'content': _system(snapshot)},
    for (final t in history) {'role': t.fromUser ? 'user' : 'assistant', 'content': t.text},
  ]);

  /// A one-off answer to [prompt] under [system] instructions. With [json],
  /// the model is constrained to reply with a JSON object.
  Future<String> complete({
    required String system,
    required String prompt,
    bool json = false,
    double temperature = 0.3,
  }) => _chat(
    [
      {'role': 'system', 'content': system},
      {'role': 'user', 'content': prompt},
    ],
    json: json,
    temperature: temperature,
  );

  Future<String> _chat(
    List<Map<String, String>> messages, {
    bool json = false,
    double temperature = 0.2,
  }) async {
    final body = {
      'model': coachModel,
      'stream': false,
      'keep_alive': '10m',
      'format': ?(json ? 'json' : null),
      // Room for the training data plus a conversation.
      'options': {'temperature': temperature, 'num_ctx': 8192},
      'messages': messages,
    };
    final http.Response r;
    try {
      r = await _http
          .post(
            Uri.parse('$coachUrl/api/chat'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const CoachUnavailable('The coach took too long to answer. Try a shorter question.');
    } catch (_) {
      throw const CoachUnavailable(
        'Can\'t reach the coach on your PC. Make sure Ollama is running and the phone is '
        'connected.',
      );
    }
    if (r.statusCode == 404) {
      throw const CoachUnavailable(
        'The coach model isn\'t downloaded on your PC. Run: ollama pull $coachModel',
      );
    }
    if (r.statusCode != 200) {
      throw CoachUnavailable('The coach failed to answer (error ${r.statusCode}).');
    }
    final decoded = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final content = ((decoded['message'] as Map?)?['content'] as String?)?.trim() ?? '';
    if (content.isEmpty) throw const CoachUnavailable('The coach sent an empty answer.');
    return content;
  }
}
