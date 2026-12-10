import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'data/units.dart';
import 'data/workout_store.dart';
import 'diet/targets.dart';
import 'gym/consistency.dart';
import 'gym/splits.dart';
import 'ai/ai_settings.dart';
import 'reminders/reminders.dart';
import 'theme/theme_mode.dart';
import 'ui/widgets/rest_timer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The camera math assumes an upright phone.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final store = await WorkoutStore.open();
  await loadWeightUnit();
  await loadRestSeconds();
  await loadDietProfile();
  await loadThemeMode();
  await loadWeeklyGoal();
  await loadTrainingSplit();
  await loadGroqKey();
  await loadGymReminder();
  runApp(AppScope(store: store, child: const PlumbApp()));
}
