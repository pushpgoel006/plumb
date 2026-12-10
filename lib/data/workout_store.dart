import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../ai/weekly_report.dart';
import '../diet/diet_log.dart';
import '../diet/food_catalog.dart';
import '../engine/rep_counter.dart';
import '../gym/gym_catalog.dart';
import 'routines.dart';
import 'units.dart';

/// One finished set, as stored.
class SavedSet {
  const SavedSet({
    this.id,
    required this.exerciseId,
    required this.startedAt,
    required this.duration,
    required this.fullReps,
    required this.shortReps,
    required this.formScore,
    this.fatigueWarned = false,
    this.entryId,
  });

  final int? id;
  final String exerciseId;
  final DateTime startedAt;
  final Duration duration;
  final int fullReps;
  final int shortReps;

  /// Average score of the full reps, 0..100. Null when there were none.
  final int? formScore;

  /// True when the fatigue warning fired during the set.
  final bool fatigueWarned;

  /// The gym log entry this set was saved into, so it isn't counted twice.
  /// Null for camera sets from before camera and log were joined.
  final int? entryId;

  factory SavedSet.fromReps({
    required String exerciseId,
    required DateTime startedAt,
    required Duration duration,
    required List<RepRecord> reps,
    bool fatigueWarned = false,
  }) {
    final full = reps.where((r) => r.full).toList();
    return SavedSet(
      exerciseId: exerciseId,
      startedAt: startedAt,
      duration: duration,
      fullReps: full.length,
      shortReps: reps.length - full.length,
      fatigueWarned: fatigueWarned,
      formScore: full.isEmpty
          ? null
          : (full.fold<int>(0, (sum, r) => sum + r.score) / full.length).round(),
    );
  }

  factory SavedSet._fromRow(Map<String, Object?> row) => SavedSet(
    id: row['id'] as int,
    exerciseId: row['exercise_id'] as String,
    startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at'] as int),
    duration: Duration(milliseconds: row['duration_ms'] as int),
    fullReps: row['full_reps'] as int,
    shortReps: row['short_reps'] as int,
    formScore: row['form_score'] as int?,
    fatigueWarned: row['fatigue_warned'] == 1,
    entryId: row['entry_id'] as int?,
  );
}

/// "45 s", "12 min", "1 h 5 min", "2:30".
String formatSeconds(int s) {
  if (s < 60) return '$s s';
  if (s % 60 != 0 && s < 600) return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')} min';
  final m = (s / 60).round();
  return m < 60 ? '$m min' : '${m ~/ 60} h${m % 60 == 0 ? '' : ' ${m % 60} min'}';
}

/// "400 m", "5.2 km".
String formatMeters(double m) {
  if (m < 1000) return '${m.round()} m';
  final km = m / 1000;
  return '${km == km.roundToDouble() ? km.toStringAsFixed(0) : km.toStringAsFixed(km < 10 ? 2 : 1).replaceFirst(RegExp(r'0$'), '')} km';
}

/// One set in the gym log. Any value may be missing.
class LogSet {
  const LogSet({this.weightKg, this.reps, this.seconds, this.meters, this.drop = false});
  final double? weightKg;
  final int? reps;

  /// Time, for cardio and holds like a plank.
  final int? seconds;

  /// Distance, for runs, rides, rows, swims and sled pushes.
  final double? meters;

  /// A drop set: lighter weight straight after the set before, no rest.
  final bool drop;

  bool get isEmpty => weightKg == null && reps == null && seconds == null && meters == null;

  /// "60 kg × 10", "60 kg", "10 reps", "30 min · 5.2 km", "45 s".
  String get text {
    final w = weightKg == null ? null : formatWeight(weightKg!);
    final r = reps == null ? null : '$reps';
    final lift = w != null && r != null ? '$w × $r' : (w ?? (r == null ? null : '$r reps'));
    final parts = [
      ?lift,
      ?(seconds == null ? null : formatSeconds(seconds!)),
      ?(meters == null ? null : formatMeters(meters!)),
    ];
    return parts.isEmpty ? '' : parts.join(' · ');
  }
}

/// One exercise logged in the gym.
class LogEntry {
  const LogEntry({
    required this.id,
    required this.exerciseId,
    required this.loggedAt,
    required this.sets,
  });

  final int id;
  final String exerciseId;
  final DateTime loggedAt;
  final List<LogSet> sets;

  /// "3 sets: 60 kg × 10, 60 kg × 8, 55 kg × 8", or "Logged without sets".
  /// Dumbbell work says the weights are per hand.
  String get summary {
    if (sets.isEmpty) return 'Logged without sets';
    final drops = sets.where((s) => s.drop).length;
    final n = sets.length - drops;
    final ex = gymExerciseById(exerciseId);
    final perHand = ex != null && ex.perHand && !ex.oneSided && sets.any((s) => s.weightKg != null);
    final count =
        '$n ${n == 1 ? 'set' : 'sets'}'
        '${drops == 0 ? '' : ' + $drops ${drops == 1 ? 'drop' : 'drops'}'}';
    // A drop set follows its set with an arrow: "80 kg × 6 → 60 kg × 8".
    final parts = StringBuffer();
    for (final (i, set) in sets.indexed) {
      if (i > 0) parts.write(set.drop ? ' → ' : ', ');
      parts.write(set.text);
    }
    return '$count${perHand ? ' (per hand)' : ''}: $parts';
  }
}

/// A progress photo for a day.
class DayPhoto {
  const DayPhoto({required this.id, required this.day, required this.path});
  final int id;

  /// Midnight, local time.
  final DateTime day;

  /// The image file in the app's own folder.
  final String path;
}

/// One stored rep, with the set it belongs to.
class RepRow {
  const RepRow({
    required this.setId,
    required this.exerciseId,
    required this.setStartedAt,
    required this.rep,
  });

  final int setId;
  final String exerciseId;
  final DateTime setStartedAt;
  final RepRecord rep;
}

class WeekTotal {
  const WeekTotal(this.weekStart, this.reps);
  final DateTime weekStart;
  final int reps;
}

/// Local SQLite storage. Everything stays on the phone; no video is saved,
/// only the numbers each rep produced.
class WorkoutStore {
  WorkoutStore._(this._db);

  final Database _db;

  static Future<WorkoutStore> open() async {
    final path = p.join(await getDatabasesPath(), 'plumb.db');
    final db = await openDatabase(
      path,
      version: 9,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onUpgrade: (db, from, _) async {
        if (from < 2) await _createLogTables(db);
        if (from < 3) await _createV3Tables(db);
        if (from < 4) await _createV4Columns(db);
        if (from < 5) await _createDietTables(db);
        if (from < 6) await _createPhotoTable(db);
        if (from < 7) await _createV7Columns(db);
        if (from < 8) await _createV8Columns(db);
        if (from < 9) await _createV9Columns(db);
      },
      onCreate: (db, _) async {
        await _createLogTables(db);
        await db.execute('''
          CREATE TABLE sets (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            exercise_id TEXT NOT NULL,
            started_at INTEGER NOT NULL,
            duration_ms INTEGER NOT NULL,
            full_reps INTEGER NOT NULL,
            short_reps INTEGER NOT NULL,
            form_score INTEGER
          )''');
        await db.execute('''
          CREATE TABLE reps (
            set_id INTEGER NOT NULL REFERENCES sets(id) ON DELETE CASCADE,
            idx INTEGER NOT NULL,
            full INTEGER NOT NULL,
            deepest_angle REAL NOT NULL,
            duration_ms INTEGER NOT NULL,
            faults TEXT NOT NULL,
            PRIMARY KEY (set_id, idx)
          )''');
        await db.execute('CREATE INDEX sets_by_exercise ON sets(exercise_id, started_at)');
        // Needs the sets and log tables above.
        await _createV3Tables(db);
        await _createV4Columns(db);
        await _createDietTables(db);
        await _createPhotoTable(db);
        await _createV7Columns(db);
        await _createV8Columns(db);
        await _createV9Columns(db);
      },
    );
    return WorkoutStore._(db);
  }

  /// Version 9: time and distance on gym sets, for cardio and holds.
  static Future<void> _createV9Columns(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE log_sets ADD COLUMN duration_s INTEGER');
    await db.execute('ALTER TABLE log_sets ADD COLUMN distance_m REAL');
  }

  /// Version 8: fat and carbs in the food log, your foods and saved meals.
  static Future<void> _createV8Columns(DatabaseExecutor db) async {
    for (final t in ['food_log', 'custom_foods', 'saved_meal_items']) {
      await db.execute('ALTER TABLE $t ADD COLUMN fat REAL');
      await db.execute('ALTER TABLE $t ADD COLUMN carbs REAL');
    }
  }

  /// Version 7: drop sets in the gym log.
  static Future<void> _createV7Columns(DatabaseExecutor db) =>
      db.execute('ALTER TABLE log_sets ADD COLUMN drop_set INTEGER NOT NULL DEFAULT 0');

  /// Gym log: one entry per exercise logged, with optional sets of weight and reps.
  static Future<void> _createLogTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE log_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        exercise_id TEXT NOT NULL,
        logged_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE log_sets (
        entry_id INTEGER NOT NULL REFERENCES log_entries(id) ON DELETE CASCADE,
        idx INTEGER NOT NULL,
        weight_kg REAL,
        reps INTEGER,
        PRIMARY KEY (entry_id, idx)
      )''');
    await db.execute('CREATE INDEX log_by_time ON log_entries(logged_at)');
  }

  /// Version 3: workout sessions (a day's entries grouped, with start and
  /// end), routines (saved workouts, yours or AI-made), weekly reports, and a
  /// flag for camera sets where the fatigue warning fired.
  static Future<void> _createV3Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE workouts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        started_at INTEGER NOT NULL,
        ended_at INTEGER,
        routine_id INTEGER
      )''');
    await db.execute('ALTER TABLE log_entries ADD COLUMN workout_id INTEGER');
    await db.execute('''
      CREATE TABLE routines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        source TEXT NOT NULL DEFAULT 'user',
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE routine_items (
        routine_id INTEGER NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
        idx INTEGER NOT NULL,
        exercise_id TEXT NOT NULL,
        target_sets INTEGER,
        target_reps INTEGER,
        target_weight_kg REAL,
        PRIMARY KEY (routine_id, idx)
      )''');
    await db.execute('''
      CREATE TABLE weekly_reports (
        week_start INTEGER PRIMARY KEY,
        stats TEXT NOT NULL,
        text TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('ALTER TABLE sets ADD COLUMN fatigue_warned INTEGER NOT NULL DEFAULT 0');
  }

  // ---------------------------------------------------------------------------
  // Routines and workout sessions
  // ---------------------------------------------------------------------------

  Future<List<Routine>> routines() async {
    final rows = await _db.query('routines', orderBy: 'created_at DESC');
    if (rows.isEmpty) return const [];
    final items = await _db.query('routine_items', orderBy: 'routine_id, idx');
    final byRoutine = <int, List<RoutineItem>>{};
    for (final i in items) {
      byRoutine
          .putIfAbsent(i['routine_id'] as int, () => [])
          .add(
            RoutineItem(
              exerciseId: i['exercise_id'] as String,
              targetSets: i['target_sets'] as int?,
              targetReps: i['target_reps'] as int?,
              targetWeightKg: (i['target_weight_kg'] as num?)?.toDouble(),
            ),
          );
    }
    return [
      for (final r in rows)
        Routine(
          id: r['id'] as int,
          name: r['name'] as String,
          source: r['source'] as String,
          items: byRoutine[r['id']] ?? const [],
        ),
    ];
  }

  /// Inserts a new routine, or replaces an existing one's name and items.
  Future<int> saveRoutine(Routine routine) {
    return _db.transaction((txn) async {
      final int id;
      if (routine.id == null) {
        id = await txn.insert('routines', {
          'name': routine.name,
          'source': routine.source,
          'created_at': DateTime.now().millisecondsSinceEpoch,
        });
      } else {
        id = routine.id!;
        await txn.update('routines', {'name': routine.name}, where: 'id = ?', whereArgs: [id]);
        await txn.delete('routine_items', where: 'routine_id = ?', whereArgs: [id]);
      }
      for (var i = 0; i < routine.items.length; i++) {
        final it = routine.items[i];
        await txn.insert('routine_items', {
          'routine_id': id,
          'idx': i,
          'exercise_id': it.exerciseId,
          'target_sets': it.targetSets,
          'target_reps': it.targetReps,
          'target_weight_kg': it.targetWeightKg,
        });
      }
      return id;
    });
  }

  Future<void> deleteRoutine(int id) async {
    await _db.delete('routine_items', where: 'routine_id = ?', whereArgs: [id]);
    await _db.delete('routines', where: 'id = ?', whereArgs: [id]);
  }

  /// Starts a workout session; entries logged during it carry its id.
  Future<int> startWorkout({int? routineId}) => _db.insert('workouts', {
    'started_at': DateTime.now().millisecondsSinceEpoch,
    'routine_id': routineId,
  });

  Future<void> finishWorkout(int id) => _db.update(
    'workouts',
    {'ended_at': DateTime.now().millisecondsSinceEpoch},
    where: 'id = ?',
    whereArgs: [id],
  );

  /// Removes a workout that ended with nothing logged.
  Future<void> discardEmptyWorkout(int id) async {
    final n = Sqflite.firstIntValue(
      await _db.rawQuery('SELECT COUNT(*) FROM log_entries WHERE workout_id = ?', [id]),
    );
    if ((n ?? 0) == 0) await _db.delete('workouts', where: 'id = ?', whereArgs: [id]);
  }

  /// Version 4: camera sets point at the log entry they were saved into.
  static Future<void> _createV4Columns(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE sets ADD COLUMN entry_id INTEGER');
  }

  /// Version 5: the Diet tab. Food log entries keep their own calories and
  /// protein, so they never change when the food list does.
  static Future<void> _createDietTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE food_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        at INTEGER NOT NULL,
        meal TEXT NOT NULL,
        food_id TEXT NOT NULL,
        name TEXT NOT NULL,
        amount_text TEXT NOT NULL,
        kcal REAL NOT NULL,
        protein REAL NOT NULL
      )''');
    await db.execute('CREATE INDEX food_log_by_time ON food_log(at)');
    await db.execute('''
      CREATE TABLE custom_foods (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        unit TEXT NOT NULL,
        kcal REAL NOT NULL,
        protein REAL NOT NULL,
        grams REAL,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE saved_meals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE saved_meal_items (
        meal_id INTEGER NOT NULL REFERENCES saved_meals(id) ON DELETE CASCADE,
        idx INTEGER NOT NULL,
        food_id TEXT NOT NULL,
        name TEXT NOT NULL,
        amount_text TEXT NOT NULL,
        kcal REAL NOT NULL,
        protein REAL NOT NULL,
        PRIMARY KEY (meal_id, idx)
      )''');
    await db.execute('''
      CREATE TABLE bodyweight (
        day INTEGER PRIMARY KEY,
        kg REAL NOT NULL
      )''');
  }

  /// Version 6: progress photos, one or more per day. The images are files
  /// in the app's own folder; this table records which day each is for.
  static Future<void> _createPhotoTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE day_photos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        day INTEGER NOT NULL,
        path TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('CREATE INDEX day_photos_by_day ON day_photos(day)');
  }

  // ---------------------------------------------------------------------------
  // Progress photos
  // ---------------------------------------------------------------------------

  Future<int> addPhoto(DateTime day, String path) => _db.insert('day_photos', {
    'day': DateTime(day.year, day.month, day.day).millisecondsSinceEpoch,
    'path': path,
    'created_at': DateTime.now().millisecondsSinceEpoch,
  });

  Future<void> deletePhoto(int id) => _db.delete('day_photos', where: 'id = ?', whereArgs: [id]);

  /// Every photo, oldest first (for looking back), or one day's.
  Future<List<DayPhoto>> photos({DateTime? day}) async {
    final rows = await _db.query(
      'day_photos',
      where: day == null ? null : 'day = ?',
      whereArgs: day == null
          ? null
          : [DateTime(day.year, day.month, day.day).millisecondsSinceEpoch],
      orderBy: 'day, created_at',
    );
    return [
      for (final r in rows)
        DayPhoto(
          id: r['id'] as int,
          day: DateTime.fromMillisecondsSinceEpoch(r['day'] as int),
          path: r['path'] as String,
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Diet
  // ---------------------------------------------------------------------------

  Future<int> addFood(FoodLogEntry e) => _db.insert('food_log', {
    'at': e.at.millisecondsSinceEpoch,
    'meal': e.meal.name,
    'food_id': e.foodId,
    'name': e.name,
    'amount_text': e.amountText,
    'kcal': e.kcal,
    'protein': e.protein,
    'fat': e.fat,
    'carbs': e.carbs,
  });

  Future<void> deleteFood(int id) => _db.delete('food_log', where: 'id = ?', whereArgs: [id]);

  /// Food logged from [since] up to [until], oldest first.
  Future<List<FoodLogEntry>> foodLog({required DateTime since, required DateTime until}) async {
    final rows = await _db.query(
      'food_log',
      where: 'at >= ? AND at < ?',
      whereArgs: [since.millisecondsSinceEpoch, until.millisecondsSinceEpoch],
      orderBy: 'at',
    );
    return [for (final r in rows) _foodFromRow(r)];
  }

  static FoodLogEntry _foodFromRow(Map<String, Object?> r) => FoodLogEntry(
    id: r['id'] as int?,
    at: DateTime.fromMillisecondsSinceEpoch(r['at'] as int),
    meal: Meal.values.asNameMap()[r['meal']] ?? Meal.snacks,
    foodId: r['food_id'] as String,
    name: r['name'] as String,
    amountText: r['amount_text'] as String,
    kcal: (r['kcal'] as num).toDouble(),
    protein: (r['protein'] as num).toDouble(),
    fat: (r['fat'] as num?)?.toDouble(),
    carbs: (r['carbs'] as num?)?.toDouble(),
  );

  /// How often each food was logged in the last [days] days.
  Future<Map<String, int>> foodUsage({int days = 90}) async {
    final since = DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    final rows = await _db.rawQuery(
      'SELECT food_id, COUNT(*) AS n FROM food_log WHERE at >= ? GROUP BY food_id',
      [since],
    );
    return {for (final r in rows) r['food_id'] as String: r['n'] as int};
  }

  /// The most recent entry for each food, newest first (for "Recent").
  Future<List<FoodLogEntry>> recentFoods({int limit = 15}) async {
    final rows = await _db.rawQuery(
      'SELECT * FROM food_log WHERE id IN (SELECT MAX(id) FROM food_log GROUP BY food_id) '
      'ORDER BY at DESC LIMIT ?',
      [limit],
    );
    return [for (final r in rows) _foodFromRow(r)];
  }

  Future<List<FoodItem>> customFoods() async {
    final rows = await _db.query('custom_foods', orderBy: 'name');
    return [
      for (final r in rows)
        FoodItem(
          id: 'my:${r['id']}',
          name: r['name'] as String,
          unit: r['unit'] as String,
          kcal: (r['kcal'] as num).toDouble(),
          protein: (r['protein'] as num).toDouble(),
          grams: (r['grams'] as num?)?.toDouble(),
          fat: (r['fat'] as num?)?.toDouble(),
          carbs: (r['carbs'] as num?)?.toDouble(),
        ),
    ];
  }

  Future<FoodItem> addCustomFood({
    required String name,
    required String unit,
    required double kcal,
    required double protein,
    double? grams,
    double? fat,
    double? carbs,
  }) async {
    final id = await _db.insert('custom_foods', {
      'name': name,
      'unit': unit,
      'kcal': kcal,
      'protein': protein,
      'grams': grams,
      'fat': fat,
      'carbs': carbs,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    return FoodItem(
      id: 'my:$id',
      name: name,
      unit: unit,
      kcal: kcal,
      protein: protein,
      grams: grams,
      fat: fat,
      carbs: carbs,
    );
  }

  Future<List<SavedMeal>> savedMeals() async {
    final meals = await _db.query('saved_meals', orderBy: 'name');
    if (meals.isEmpty) return const [];
    final items = await _db.query('saved_meal_items', orderBy: 'meal_id, idx');
    final byMeal = <int, List<FoodLogEntry>>{};
    for (final r in items) {
      byMeal
          .putIfAbsent(r['meal_id'] as int, () => [])
          .add(
            FoodLogEntry(
              at: DateTime.now(),
              meal: Meal.snacks,
              foodId: r['food_id'] as String,
              name: r['name'] as String,
              amountText: r['amount_text'] as String,
              kcal: (r['kcal'] as num).toDouble(),
              protein: (r['protein'] as num).toDouble(),
              fat: (r['fat'] as num?)?.toDouble(),
              carbs: (r['carbs'] as num?)?.toDouble(),
            ),
          );
    }
    return [
      for (final m in meals)
        SavedMeal(
          id: m['id'] as int,
          name: m['name'] as String,
          items: byMeal[m['id']] ?? const [],
        ),
    ];
  }

  Future<int> saveMeal(String name, List<FoodLogEntry> items) {
    return _db.transaction((txn) async {
      final id = await txn.insert('saved_meals', {
        'name': name,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
      for (var i = 0; i < items.length; i++) {
        final e = items[i];
        await txn.insert('saved_meal_items', {
          'meal_id': id,
          'idx': i,
          'food_id': e.foodId,
          'name': e.name,
          'amount_text': e.amountText,
          'kcal': e.kcal,
          'protein': e.protein,
          'fat': e.fat,
          'carbs': e.carbs,
        });
      }
      return id;
    });
  }

  Future<void> deleteSavedMeal(int id) async {
    await _db.delete('saved_meal_items', where: 'meal_id = ?', whereArgs: [id]);
    await _db.delete('saved_meals', where: 'id = ?', whereArgs: [id]);
  }

  /// Records the day's bodyweight (one reading per day; a new one replaces it).
  Future<void> setBodyweight(DateTime day, double kg) => _db.insert('bodyweight', {
    'day': DateTime(day.year, day.month, day.day).millisecondsSinceEpoch,
    'kg': kg,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteBodyweight(DateTime day) => _db.delete(
    'bodyweight',
    where: 'day = ?',
    whereArgs: [DateTime(day.year, day.month, day.day).millisecondsSinceEpoch],
  );

  /// Bodyweight readings since [since], oldest first.
  Future<List<WeighIn>> bodyweights({DateTime? since}) async {
    final rows = await _db.query(
      'bodyweight',
      where: since == null ? null : 'day >= ?',
      whereArgs: since == null ? null : [since.millisecondsSinceEpoch],
      orderBy: 'day',
    );
    return [
      for (final r in rows)
        WeighIn(DateTime.fromMillisecondsSinceEpoch(r['day'] as int), (r['kg'] as num).toDouble()),
    ];
  }

  // ---------------------------------------------------------------------------
  // Backup
  // ---------------------------------------------------------------------------

  /// Every table, parents before children, so a restore can insert in order.
  static const backupTables = [
    'routines',
    'routine_items',
    'workouts',
    'log_entries',
    'log_sets',
    'sets',
    'reps',
    'weekly_reports',
    'custom_foods',
    'food_log',
    'saved_meals',
    'saved_meal_items',
    'bodyweight',
    'day_photos',
  ];

  static const backupFormat = 'plumb-backup';

  /// All your data as one JSON-ready map.
  Future<Map<String, Object?>> exportAll() async {
    return {
      'format': backupFormat,
      'version': 8,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': {for (final t in backupTables) t: await _db.query(t)},
    };
  }

  /// Replaces all data with a backup made by [exportAll]. Throws a
  /// [FormatException] (and changes nothing) if it isn't one.
  Future<int> importAll(Map<String, Object?> backup) async {
    if (backup['format'] != backupFormat || backup['tables'] is! Map) {
      throw const FormatException('This file is not a Plumb backup.');
    }
    final tables = backup['tables']! as Map;
    var rows = 0;
    await _db.transaction((txn) async {
      for (final t in backupTables.reversed) {
        await txn.delete(t);
      }
      for (final t in backupTables) {
        final list = tables[t];
        if (list is! List) continue;
        for (final row in list) {
          if (row is! Map) continue;
          await txn.insert(t, Map<String, Object?>.from(row));
          rows++;
        }
      }
    });
    return rows;
  }

  // ---------------------------------------------------------------------------
  // Camera sets in the gym log
  // ---------------------------------------------------------------------------

  /// Puts a counted camera set into the gym log: added to the entry for the
  /// same exercise logged in the last [window] (another set of the same
  /// exercise), or a new entry. Returns the entry id.
  Future<int> logCameraSet(
    int setId,
    String exerciseId,
    DateTime at,
    LogSet set, {
    Duration window = const Duration(minutes: 45),
  }) async {
    final recent = await _db.query(
      'log_entries',
      columns: ['id'],
      where: 'exercise_id = ? AND logged_at >= ?',
      whereArgs: [exerciseId, at.subtract(window).millisecondsSinceEpoch],
      orderBy: 'logged_at DESC',
      limit: 1,
    );
    final int entryId;
    if (recent.isEmpty) {
      entryId = await addLogEntry(exerciseId, at, [set]);
    } else {
      entryId = recent.first['id'] as int;
      await appendLogSet(entryId, set);
    }
    await linkCameraSet(setId, entryId);
    return entryId;
  }

  Future<void> linkCameraSet(int setId, int entryId) =>
      _db.update('sets', {'entry_id': entryId}, where: 'id = ?', whereArgs: [setId]);

  /// Adds one set to the end of an entry.
  Future<void> appendLogSet(int entryId, LogSet set) async {
    final n = Sqflite.firstIntValue(
      await _db.rawQuery('SELECT COALESCE(MAX(idx), 0) FROM log_sets WHERE entry_id = ?', [
        entryId,
      ]),
    );
    await _db.insert('log_sets', {
      'entry_id': entryId,
      'idx': (n ?? 0) + 1,
      'weight_kg': set.weightKg,
      'reps': set.reps,
      'duration_s': set.seconds,
      'distance_m': set.meters,
      'drop_set': set.drop ? 1 : 0,
    });
  }

  /// Replaces an entry's sets (editing a logged exercise).
  Future<void> updateLogEntry(int entryId, List<LogSet> sets) {
    return _db.transaction((txn) async {
      await txn.delete('log_sets', where: 'entry_id = ?', whereArgs: [entryId]);
      for (var i = 0; i < sets.length; i++) {
        await txn.insert('log_sets', {
          'entry_id': entryId,
          'idx': i + 1,
          'weight_kg': sets[i].weightKg,
          'reps': sets[i].reps,
          'duration_s': sets[i].seconds,
          'distance_m': sets[i].meters,
          'drop_set': sets[i].drop ? 1 : 0,
        });
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Weekly reports
  // ---------------------------------------------------------------------------

  Future<WeeklyReport?> weeklyReport(DateTime weekStart) async {
    final rows = await _db.query(
      'weekly_reports',
      where: 'week_start = ?',
      whereArgs: [weekStart.millisecondsSinceEpoch],
    );
    if (rows.isEmpty) return null;
    final stats = jsonDecode(rows.first['stats'] as String) as Map<String, Object?>;
    return WeeklyReport(
      weekStart: weekStart,
      stats: stats,
      text: rows.first['text'] as String,
      byCoach: stats['_by_coach'] == true,
    );
  }

  Future<void> saveWeeklyReport(WeeklyReport report) => _db.insert('weekly_reports', {
    'week_start': report.weekStart.millisecondsSinceEpoch,
    'stats': jsonEncode({...report.stats, '_by_coach': report.byCoach}),
    'text': report.text,
    'created_at': DateTime.now().millisecondsSinceEpoch,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  // ---------------------------------------------------------------------------
  // Gym log
  // ---------------------------------------------------------------------------

  /// Logs one exercise. [sets] may be empty: the exercise is logged on its own.
  Future<int> addLogEntry(String exerciseId, DateTime at, List<LogSet> sets, {int? workoutId}) {
    return _db.transaction((txn) async {
      final id = await txn.insert('log_entries', {
        'exercise_id': exerciseId,
        'logged_at': at.millisecondsSinceEpoch,
        'workout_id': ?workoutId,
      });
      for (var i = 0; i < sets.length; i++) {
        await txn.insert('log_sets', {
          'entry_id': id,
          'idx': i + 1,
          'weight_kg': sets[i].weightKg,
          'reps': sets[i].reps,
          'duration_s': sets[i].seconds,
          'distance_m': sets[i].meters,
          'drop_set': sets[i].drop ? 1 : 0,
        });
      }
      return id;
    });
  }

  Future<void> deleteLogEntry(int id) async {
    await _db.update('sets', {'entry_id': null}, where: 'entry_id = ?', whereArgs: [id]);
    await _db.delete('log_sets', where: 'entry_id = ?', whereArgs: [id]);
    await _db.delete('log_entries', where: 'id = ?', whereArgs: [id]);
  }

  /// Log entries in a time range (oldest first), or all of them.
  Future<List<LogEntry>> logEntries({DateTime? since, DateTime? until, String? exerciseId}) async {
    final where = <String>[];
    final args = <Object>[];
    if (since != null) {
      where.add('logged_at >= ?');
      args.add(since.millisecondsSinceEpoch);
    }
    if (until != null) {
      where.add('logged_at < ?');
      args.add(until.millisecondsSinceEpoch);
    }
    if (exerciseId != null) {
      where.add('exercise_id = ?');
      args.add(exerciseId);
    }
    final entries = await _db.query(
      'log_entries',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'logged_at',
    );
    if (entries.isEmpty) return const [];
    final ids = entries.map((e) => e['id'] as int).toList();
    final sets = await _db.query(
      'log_sets',
      where: 'entry_id IN (${List.filled(ids.length, '?').join(',')})',
      whereArgs: ids,
      orderBy: 'entry_id, idx',
    );
    final byEntry = <int, List<LogSet>>{};
    for (final s in sets) {
      byEntry
          .putIfAbsent(s['entry_id'] as int, () => [])
          .add(
            LogSet(
              weightKg: (s['weight_kg'] as num?)?.toDouble(),
              reps: s['reps'] as int?,
              seconds: s['duration_s'] as int?,
              meters: (s['distance_m'] as num?)?.toDouble(),
              drop: s['drop_set'] == 1,
            ),
          );
    }
    return [
      for (final e in entries)
        LogEntry(
          id: e['id'] as int,
          exerciseId: e['exercise_id'] as String,
          loggedAt: DateTime.fromMillisecondsSinceEpoch(e['logged_at'] as int),
          sets: byEntry[e['id']] ?? const [],
        ),
    ];
  }

  /// The most recent entry for an exercise, for "last time" hints.
  Future<LogEntry?> lastLogEntry(String exerciseId) async {
    final rows = await _db.query(
      'log_entries',
      columns: ['logged_at'],
      where: 'exercise_id = ?',
      whereArgs: [exerciseId],
      orderBy: 'logged_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(rows.first['logged_at'] as int);
    final list = await logEntries(
      since: at,
      until: at.add(const Duration(milliseconds: 1)),
      exerciseId: exerciseId,
    );
    return list.isEmpty ? null : list.last;
  }

  Future<int> saveSet(SavedSet set, List<RepRecord> reps) {
    return _db.transaction((txn) async {
      final id = await txn.insert('sets', {
        'exercise_id': set.exerciseId,
        'started_at': set.startedAt.millisecondsSinceEpoch,
        'duration_ms': set.duration.inMilliseconds,
        'full_reps': set.fullReps,
        'short_reps': set.shortReps,
        'form_score': set.formScore,
        'fatigue_warned': set.fatigueWarned ? 1 : 0,
      });
      final batch = txn.batch();
      for (final r in reps) {
        batch.insert('reps', {
          'set_id': id,
          'idx': r.index,
          'full': r.full ? 1 : 0,
          'deepest_angle': r.deepestAngle,
          'duration_ms': r.duration.inMilliseconds,
          'faults': r.faultIds.join(','),
        });
      }
      await batch.commit(noResult: true);
      return id;
    });
  }

  Future<List<SavedSet>> sets({String? exerciseId, DateTime? since, int limit = 200}) async {
    final where = <String>[];
    final args = <Object>[];
    if (exerciseId != null) {
      where.add('exercise_id = ?');
      args.add(exerciseId);
    }
    if (since != null) {
      where.add('started_at >= ?');
      args.add(since.millisecondsSinceEpoch);
    }
    final rows = await _db.query(
      'sets',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'started_at DESC',
      limit: limit,
    );
    return rows.map(SavedSet._fromRow).toList();
  }

  Future<List<RepRecord>> repsFor(int setId) async {
    final rows = await _db.query('reps', where: 'set_id = ?', whereArgs: [setId], orderBy: 'idx');
    return rows.map(_repFromRow).toList();
  }

  /// Every rep since [since], with its set, oldest first. Optionally one exercise only.
  Future<List<RepRow>> repRows({required DateTime since, String? exerciseId}) async {
    final rows = await _db.rawQuery(
      'SELECT r.*, s.exercise_id, s.started_at FROM reps r JOIN sets s ON s.id = r.set_id '
      'WHERE s.started_at >= ?${exerciseId == null ? '' : ' AND s.exercise_id = ?'} '
      'ORDER BY s.started_at, r.idx',
      [since.millisecondsSinceEpoch, ?exerciseId],
    );
    return [
      for (final r in rows)
        RepRow(
          setId: r['set_id'] as int,
          exerciseId: r['exercise_id'] as String,
          setStartedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at'] as int),
          rep: _repFromRow(r),
        ),
    ];
  }

  /// Every rep of the latest [count] sets, oldest first. Optionally one exercise only.
  Future<List<RepRow>> repsOfLatestSets(int count, {String? exerciseId}) async {
    final filter = exerciseId == null ? '' : 'WHERE exercise_id = ?';
    final rows = await _db.rawQuery(
      'SELECT r.*, s.exercise_id, s.started_at FROM reps r JOIN sets s ON s.id = r.set_id '
      'WHERE s.id IN (SELECT id FROM sets $filter ORDER BY started_at DESC LIMIT ?) '
      'ORDER BY s.started_at, r.idx',
      [?exerciseId, count],
    );
    return [
      for (final r in rows)
        RepRow(
          setId: r['set_id'] as int,
          exerciseId: r['exercise_id'] as String,
          setStartedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at'] as int),
          rep: _repFromRow(r),
        ),
    ];
  }

  static RepRecord _repFromRow(Map<String, Object?> r) {
    final faults = r['faults'] as String;
    return RepRecord(
      index: r['idx'] as int,
      full: r['full'] == 1,
      deepestAngle: (r['deepest_angle'] as num).toDouble(),
      duration: Duration(milliseconds: r['duration_ms'] as int),
      faultIds: faults.isEmpty ? const [] : faults.split(','),
    );
  }

  /// Highest full-rep count in a single set, per exercise.
  Future<Map<String, int>> bestSets() async {
    final rows = await _db.rawQuery(
      'SELECT exercise_id, MAX(full_reps) AS best FROM sets GROUP BY exercise_id',
    );
    return {for (final r in rows) r['exercise_id'] as String: r['best'] as int};
  }

  /// Full reps per calendar week (weeks start on Monday), oldest first.
  Future<List<WeekTotal>> weeklyTotals(String exerciseId, {int weeks = 8}) async {
    final thisWeek = startOfWeek(DateTime.now());
    DateTime week(int i) =>
        DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7 * (weeks - 1 - i));
    final first = week(0);
    final recent = await sets(exerciseId: exerciseId, since: first, limit: 10000);
    final totals = List<int>.filled(weeks, 0);
    for (final s in recent) {
      // Round through hours so a daylight-saving shift can't move a set into the wrong week.
      final days = (startOfWeek(s.startedAt).difference(first).inHours / 24).round();
      final i = days ~/ 7;
      if (i >= 0 && i < weeks) totals[i] += s.fullReps;
    }
    return [for (var i = 0; i < weeks; i++) WeekTotal(week(i), totals[i])];
  }
}

DateTime startOfWeek(DateTime t) =>
    DateTime(t.year, t.month, t.day - (t.weekday - DateTime.monday));
