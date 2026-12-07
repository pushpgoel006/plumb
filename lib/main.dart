import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'data/workout_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The camera math assumes an upright phone.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final store = await WorkoutStore.open();
  runApp(AppScope(store: store, child: const PlumbApp()));
}
