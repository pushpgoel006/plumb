import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_settings.dart';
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

/// Whether AI runs on Groq (a key is set) rather than the PC over USB.
bool get usingGroq => groqKey.value != null;

/// Where the AI runs, for the UI: "GPT-OSS 120B on Groq" or "Qwen 2.5 on your PC".
String get coachWhere => usingGroq ? 'GPT-OSS 120B on Groq' : '$coachModelLabel on your PC';

/// Short, readable name for the UI.
String get coachModelLabel {
  if (usingGroq) return 'GPT-OSS 120B';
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

/// Talks to an open-weight model: on Groq when a key is set in Settings,
/// otherwise locally in Ollama on the PC (nothing leaves the PC then).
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
      '- Keep it short: at most 4 bullet points or 3 sentences, under 90 words, no headings, '
      'no asterisks or bold. For a list, start each line with "• ". When comparing numbers '
      '(days, exercises, weights, sets), use one small table instead of a list, written as '
      'lines like "| Day | Workout |", "|---|---|", "| Mon | Chest |": at most 3 columns and '
      '7 rows, with one short sentence after it.\n\n'
      'TRAINING DATA:\n${snapshot.json}';

  /// True when the model can be reached. With a Groq key that is assumed;
  /// problems show up as a [CoachUnavailable] on the first request.
  Future<bool> isAvailable() async {
    if (usingGroq) return true;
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
  ///
  /// [fast] uses the smaller Groq model, for quick parsing jobs.
  Future<String> complete({
    required String system,
    required String prompt,
    bool json = false,
    double temperature = 0.3,
    bool fast = false,
  }) => _chat(
    [
      {'role': 'system', 'content': system},
      {'role': 'user', 'content': prompt},
    ],
    json: json,
    temperature: temperature,
    fast: fast,
  );

  Future<String> _chat(
    List<Map<String, String>> messages, {
    bool json = false,
    double temperature = 0.2,
    bool fast = false,
  }) async {
    final key = groqKey.value;
    if (key != null) return _groq(key, messages, json: json, temperature: temperature, fast: fast);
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

  /// Groq's OpenAI-style chat endpoint.
  Future<String> _groq(
    String key,
    List<Map<String, String>> messages, {
    required bool json,
    required double temperature,
    required bool fast,
  }) async {
    final body = {
      'model': fast ? groqFastModel : groqSmartModel,
      'messages': messages,
      'temperature': temperature,
      // GPT-OSS thinks before answering; a little is plenty here and faster.
      'reasoning_effort': fast ? 'low' : 'medium',
      'response_format': ?(json ? {'type': 'json_object'} : null),
    };
    final http.Response r;
    try {
      r = await _http
          .post(
            Uri.parse('$groqBase/chat/completions'),
            headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $key'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw const CoachUnavailable('Groq took too long to answer. Try again.');
    } catch (_) {
      throw const CoachUnavailable("No internet connection, so the AI can't answer right now.");
    }
    throwIfFailed(r);
    final decoded = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final choices = decoded['choices'] as List?;
    final content =
        (((choices?.firstOrNull as Map?)?['message'] as Map?)?['content'] as String?)?.trim() ?? '';
    if (content.isEmpty) throw const CoachUnavailable('The AI sent an empty answer. Try again.');
    return json ? content : plainText(content);
  }
}

/// Markdown the model may write anyway, as plain text for the app: bold and
/// italics unwrapped, "* " and "- " bullets as "• ", headings as plain lines.
String plainText(String text) => text
    .replaceAllMapped(RegExp(r'\*\*(.+?)\*\*'), (m) => m[1]!)
    .replaceAllMapped(RegExp(r'__(.+?)__'), (m) => m[1]!)
    .replaceAllMapped(RegExp(r'^\s*[*-]\s+', multiLine: true), (_) => '• ')
    .replaceAllMapped(RegExp(r'^#{1,6}\s*', multiLine: true), (_) => '')
    .replaceAllMapped(RegExp(r'(?<![*\w])\*(?!\s)(.+?)(?<!\s)\*(?![*\w])'), (m) => m[1]!)
    .trim();

/// Turns a failed Groq response into a message the user can act on.
void throwIfFailed(http.Response r) {
  if (r.statusCode == 200) return;
  throw CoachUnavailable(switch (r.statusCode) {
    401 || 403 => 'Groq rejected the API key. Check it in Settings, or make a new one.',
    429 => "Groq's free limit is reached for now. Try again in a minute.",
    413 => 'That was too much for one request. Try something shorter.',
    >= 500 => 'Groq is having trouble right now. Try again shortly.',
    _ => 'The AI request failed (error ${r.statusCode}).',
  });
}

/// Checks a key with a tiny request. Returns null when it works, otherwise
/// what went wrong.
Future<String?> testGroqKey(String key, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final r = await c
        .get(Uri.parse('$groqBase/models'), headers: {'Authorization': 'Bearer $key'})
        .timeout(const Duration(seconds: 15));
    throwIfFailed(r);
    return null;
  } on CoachUnavailable catch (e) {
    return e.message;
  } on TimeoutException {
    return "Groq didn't answer. Check your internet.";
  } catch (_) {
    return 'No internet connection.';
  }
}

/// The first JSON object in [text], for models that wrap JSON in prose.
Map<String, Object?>? firstJsonObject(String text) {
  try {
    return jsonDecode(text) as Map<String, Object?>;
  } catch (_) {}
  final start = text.indexOf('{');
  final end = text.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  try {
    return jsonDecode(text.substring(start, end + 1)) as Map<String, Object?>;
  } catch (_) {
    return null;
  }
}
