import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The Groq API key, pasted in Settings. Kept in Android's encrypted storage,
/// never in the database or the backup file, and only sent to Groq.
/// Null means AI runs on the local model over USB instead.
final groqKey = ValueNotifier<String?>(null);

const _storage = FlutterSecureStorage();
const _keyName = 'groq_api_key';

Future<void> loadGroqKey() async {
  try {
    final k = await _storage.read(key: _keyName);
    groqKey.value = (k == null || k.trim().isEmpty) ? null : k.trim();
  } catch (_) {
    groqKey.value = null;
  }
}

Future<void> setGroqKey(String? key) async {
  final k = key?.trim();
  if (k == null || k.isEmpty) {
    await _storage.delete(key: _keyName);
    groqKey.value = null;
  } else {
    await _storage.write(key: _keyName, value: k);
    groqKey.value = k;
  }
}

/// "gsk_…a1b2", so the key can be recognised without showing it.
String maskedKey(String key) =>
    key.length <= 10 ? '••••' : '${key.substring(0, 4)}…${key.substring(key.length - 4)}';

/// Groq models: the big one for writing and reasoning, the small one for
/// quick parsing, and Whisper for speech.
const groqSmartModel = 'openai/gpt-oss-120b';
const groqFastModel = 'openai/gpt-oss-20b';
const groqSpeechModel = 'whisper-large-v3-turbo';
const groqBase = 'https://api.groq.com/openai/v1';
