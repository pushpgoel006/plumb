import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app.dart';
import '../../data/dashboard_stats.dart';
import '../../engine/exercise.dart';
import '../../gym/activity.dart';
import '../../gym/day_classifier.dart';
import '../../gym/muscles.dart';
import '../../theme/app_theme.dart';
import '../../theme/theme_mode.dart';
import '../../theme/tokens.dart';
import '../../engine/rep_counter.dart' show RepRecord;
import '../../gym/form_coach.dart';
import '../widgets/exercise_icon.dart';
import '../widgets/camera_sheet.dart';
import '../widgets/category_icon.dart';
import '../widgets/settings_button.dart';
import '../widgets/dashboard_charts.dart';
import '../widgets/anatomy_model.dart';
import '../widgets/front_back_switch.dart';
import '../widgets/muscle_sheet.dart';
import '../widgets/rom_card.dart';
import '../widgets/photo_card.dart';
import '../widgets/soft_card.dart';
import '../widgets/volume_heat_map.dart';
import '../../gym/recovery.dart';
import '../../data/units.dart';
import '../../data/workout_store.dart';
import '../../gym/gym_catalog.dart' show GymCategory, GymExercise, gymExerciseById;
import '../../gym/strength.dart';
import 'exercise_detail_screen.dart';

class _ProgressData {
  const _ProgressData(
    this.entries,
    this.activity,
    this.camera,
    this.events,
    this.allSets,
    this.rom,
    this.form,
  );

  /// Form coach reports, one per camera exercise, most recent first.
  final List<FormReport> form;
  final Map<ExerciseSpec, List<int>> rom;
  final List<LogEntry> entries;
  final List<TrainingEvent> events;
  final List<SavedSet> allSets;
  final Map<DateTime, DayActivity> activity;
  final ProgressSummary camera;
}

/// The sections of Progress, shown one at a time.
enum _Section {
  body('Body', Icons.accessibility_new_rounded),
  strength('Strength', Icons.fitness_center_rounded),
  camera('Camera', Icons.videocam_outlined);

  const _Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Pill switch between the sections. The white pill slides to the chosen one.
class _SectionSwitch extends StatelessWidget {
  const _SectionSwitch({required this.value, required this.onChanged});
  final _Section value;
  final ValueChanged<_Section> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Palette.inset,
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutCubic,
            alignment: Alignment(-1 + 2 * value.index / (_Section.values.length - 1), 0),
            child: FractionallySizedBox(
              widthFactor: 1 / _Section.values.length,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Palette.surface,
                  borderRadius: BorderRadius.circular(Radii.control),
                  boxShadow: Shadows.card,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Row(
              children: [
                for (final s in _Section.values)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: s == value,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onChanged(s),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedSwitcher(
                              duration: Motion.quick,
                              child: Icon(
                                s.icon,
                                key: ValueKey(s == value),
                                size: 18,
                                color: s == value ? Palette.accent : Palette.graphite,
                              ),
                            ),
                            const SizedBox(width: Space.s),
                            AnimatedDefaultTextStyle(
                              duration: Motion.quick,
                              style: s == value
                                  ? AppType.bodyStrong
                                  : AppType.body.copyWith(color: Palette.graphite),
                              child: Text(s.label),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Progress, in two sections chosen at the top:
/// - Gym: a 3D body with the muscles worked in the chosen day, week or month in
///   red, a calendar of training days, and what was done in that period.
/// - Camera: improvement over time and form rating for camera-counted sets.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key, required this.onSetSaved, this.revision = 0});

  final VoidCallback onSetSaved;

  /// Bumped when something is logged; reloads the numbers in place.
  final int revision;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> with AutomaticKeepAliveClientMixin {
  bool _loaded = false;

  // Stay alive when swiped away, so the 3D model isn't reloaded each time.
  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(ProgressScreen old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision)
      setState(() {
        _data = _load();
      });
  }

  _Section _section = _Section.body;
  _Section _previousSection = _Section.body;

  /// Camera-exercise filter. Null means all of them.
  ExerciseSpec? _exercise;
  late Future<_ProgressData> _data;

  /// The model opens on today.
  ActivityRange _range = ActivityRange.day;
  DateTime _anchor = dayOf(DateTime.now());
  DateTime _month = dayOf(DateTime.now());

  /// Whether the model shows the back of the body.
  bool _back = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _data = _load();
    }
  }

  Future<_ProgressData> _load() async {
    final store = AppScope.storeOf(context);
    final allSets = await store.sets(limit: 5000);
    final entries = await store.logEntries();
    final reps = await store.repRows(since: DateTime.now().subtract(const Duration(days: 365)));
    final id = _exercise?.id;
    return _ProgressData(
      entries,
      buildActivity(cameraSets: allSets, logEntries: entries),
      ProgressSummary.compute(
        sets: id == null ? allSets : allSets.where((s) => s.exerciseId == id).toList(),
      ),
      trainingEvents(cameraSets: allSets, logEntries: entries),
      allSets,
      romBySet(reps),
      FormReport.build(allSets, reps, DateTime.now()),
    );
  }

  void _pickDate(DateTime day) => setState(() => _anchor = day);

  void _pickRange(ActivityRange r) => setState(() {
    _range = r;
    // Month view follows the calendar page you're looking at.
    if (r == ActivityRange.month &&
        (_anchor.year != _month.year || _anchor.month != _month.month)) {
      _anchor = DateTime(_month.year, _month.month);
    }
  });

  void _pickMonth(DateTime m) => setState(() {
    _month = m;
    if (_range == ActivityRange.month) _anchor = DateTime(m.year, m.month);
  });

  /// From the period list: jump to one day.
  void _openDay(DateTime day) => setState(() {
    _range = ActivityRange.day;
    _anchor = day;
  });

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    widget.onSetSaved();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<_ProgressData>(
      future: _data,
      builder: (context, snap) {
        final data = snap.data;
        final reduceMotion = MediaQuery.of(context).disableAnimations;
        return ListView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, navClearance),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Progress', style: AppType.display),
                      Text(DateFormat('EEEE d MMMM').format(DateTime.now()), style: AppType.small),
                    ],
                  ),
                ),
                const PhotoButton(),
                const SizedBox(width: Space.s),
                const ThemeToggleButton(),
                const SizedBox(width: Space.s),
                SettingsButton(onClosed: widget.onSetSaved),
              ],
            ),
            const SizedBox(height: Space.l),
            _SectionSwitch(
              value: _section,
              onChanged: (s) => setState(() {
                if (s == _section) return;
                _previousSection = _section;
                _section = s;
              }),
            ),
            const SizedBox(height: Space.l),
            if (data == null)
              const SizedBox(height: 400)
            else
              AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 380),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (current, previous) =>
                    Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
                transitionBuilder: (child, animation) {
                  // Sections slide in the direction of travel: going right,
                  // the new one comes from the right and the old one leaves
                  // to the left; going left, the reverse.
                  final key = (child.key! as ValueKey<_Section>).value;
                  final other = key == _section ? _previousSection : _section;
                  final side = (key.index - other.index).sign.toDouble();
                  final offset = Tween<Offset>(
                    begin: Offset(0.35 * side, 0),
                    end: Offset.zero,
                  ).animate(animation);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: offset, child: child),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey(_section),
                  child: switch (_section) {
                    _Section.body => _gym(data),
                    _Section.strength => _StrengthSection(entries: data.entries, onOpen: _push),
                    _Section.camera => _camera(data),
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  void _openMuscle(_ProgressData data, MuscleGroup m) {
    final now = DateTime.now();
    showMuscleSheet(
      context,
      muscle: m,
      recovery: RecoveryMap.compute(data.events, now),
      events: data.events,
    );
  }

  Widget _gym(_ProgressData data) {
    final period = PeriodSummary.of(data.activity, _range, _anchor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TrainerCard(
          period: period,
          back: _back,
          onFace: ({required bool back}) => setState(() => _back = back),
          onMuscle: (m) => _openMuscle(data, m),
        ),
        const SizedBox(height: Space.l),
        _CalendarCard(
          month: _month,
          range: _range,
          trainedDays: data.activity.keys.toSet(),
          period: period,
          onRange: _pickRange,
          onMonth: _pickMonth,
          onSelect: _pickDate,
        ),
        const SizedBox(height: Space.l),
        _PeriodCard(period: period, onOpenDay: _openDay),
        const SizedBox(height: Space.l),
        VolumeHeatMap(
          weeks: volumeByWeek(data.events, DateTime.now()),
          onMuscle: (m) => _openMuscle(data, m),
        ),
      ],
    );
  }

  Widget _camera(_ProgressData data) {
    if (data.form.isEmpty) {
      return SoftCard(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Count a set with the camera and this becomes your form coach: the one thing to '
              'fix, how deep you go, and where your form slips.',
              style: AppType.body,
            ),
            const SizedBox(height: Space.l),
            FilledButton.icon(
              onPressed: () => showCameraSheet(context, onDone: widget.onSetSaved),
              icon: const Icon(Icons.videocam_rounded),
              label: const Text('Count a set'),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in data.form.indexed) ...[
          _FormCard(report: r, initiallyOpen: i == 0),
          const SizedBox(height: Space.m),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 1. Gym trainer
// ---------------------------------------------------------------------------

/// "Today, Monday 7 December", "This week, 7 to 13 December", "December 2026".
String _periodTitle(PeriodSummary p) {
  final today = dayOf(DateTime.now());
  switch (p.range) {
    case ActivityRange.day:
      final diff = (today.difference(p.start).inHours / 24).round();
      final date = DateFormat('EEEE d MMMM').format(p.start);
      return switch (diff) {
        0 => 'Today, $date',
        1 => 'Yesterday, $date',
        _ => date,
      };
    case ActivityRange.week:
      final last = DateTime(p.end.year, p.end.month, p.end.day - 1);
      final span = p.start.month == last.month
          ? '${p.start.day} to ${DateFormat('d MMMM').format(last)}'
          : '${DateFormat('d MMM').format(p.start)} to ${DateFormat('d MMM').format(last)}';
      final thisWeek = !today.isBefore(p.start) && today.isBefore(p.end);
      return thisWeek ? 'This week, $span' : 'Week of $span';
    case ActivityRange.month:
      return DateFormat('MMMM yyyy').format(p.start);
  }
}

/// The big line under the model: the day's name, or how many days were trained.
String _periodHeadline(PeriodSummary p) {
  if (p.range == ActivityRange.day) {
    return p.days.isEmpty ? DayFocus.rest.label : p.days.single.focus.label;
  }
  final n = p.days.length;
  return n == 0 ? 'No training' : '$n training ${n == 1 ? 'day' : 'days'}';
}

class _TrainerCard extends StatelessWidget {
  const _TrainerCard({
    required this.period,
    required this.back,
    required this.onFace,
    required this.onMuscle,
  });

  final PeriodSummary period;
  final bool back;
  final void Function({required bool back}) onFace;
  final ValueChanged<MuscleGroup> onMuscle;

  static const _mainRed = Color(0xFFD5402D);
  static const _helperRed = Color(0xFFE79A86);

  @override
  Widget build(BuildContext context) {
    final worked = period.intensity.entries.toList()
      ..sort((a, b) {
        final byLevel = b.value.compareTo(a.value);
        if (byLevel != 0) return byLevel;
        final byDays = (period.daysPerMuscle[b.key] ?? 0).compareTo(
          period.daysPerMuscle[a.key] ?? 0,
        );
        return byDays != 0 ? byDays : a.key.index.compareTo(b.key.index);
      });
    final missed = period.regionsMissed;
    final multiDay = period.range != ActivityRange.day;

    return SoftCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.card)),
            child: Semantics(
              label: worked.isEmpty
                  ? 'Body model, no muscles trained in this period'
                  : 'Body model. Trained: ${worked.map((e) => e.key.label).join(', ')}',
              child: Container(
                height: 460,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF4B433C), Color(0xFF1D1916)],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnatomyModel(
                        intensity: period.intensity,
                        back: back,
                        onMuscleTap: onMuscle,
                      ),
                    ),
                    Positioned(
                      top: Space.m,
                      left: Space.m,
                      child: FrontBackSwitch(back: back, onChanged: onFace),
                    ),
                    Positioned(
                      top: Space.m + 6,
                      right: Space.l,
                      child: Text(
                        'Gym trainer',
                        style: AppType.small.copyWith(color: const Color(0xFFD9D2C8)),
                      ),
                    ),
                    Positioned(
                      bottom: Space.m,
                      left: Space.l,
                      child: Text(
                        'Tap a muscle. Drag to turn.',
                        style: AppType.small.copyWith(color: const Color(0xFFB3ABA0), fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(Space.l + 2, Space.l, Space.l + 2, Space.l + 2),
            // A warm coral wash under the model, where the muscles are listed.
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(Radii.card)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Palette.accent.withValues(alpha: Palette.dark ? 0.22 : 0.16),
                  Palette.accent.withValues(alpha: Palette.dark ? 0.06 : 0.03),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_periodTitle(period), style: AppType.small),
                Text(_periodHeadline(period), style: AppType.title),
                const SizedBox(height: Space.m),
                if (worked.isEmpty)
                  Text(
                    period.range == ActivityRange.day
                        ? 'Nothing trained on this day yet. Log a workout or pick a highlighted '
                              'day in the calendar.'
                        : 'Nothing trained in this period.',
                    style: AppType.body,
                  )
                else
                  Wrap(
                    spacing: Space.s,
                    runSpacing: Space.s,
                    children: [
                      for (final e in worked)
                        _MuscleChip(
                          muscle: e.key,
                          main: e.value >= 1,
                          days: multiDay ? period.daysPerMuscle[e.key] : null,
                        ),
                    ],
                  ),
                if (worked.isNotEmpty) ...[
                  const SizedBox(height: Space.m),
                  Row(
                    children: [
                      _dot(_mainRed),
                      const SizedBox(width: 6),
                      Text('Main muscles', style: AppType.small.copyWith(fontSize: 12)),
                      const SizedBox(width: Space.l),
                      _dot(_helperRed),
                      const SizedBox(width: 6),
                      Text('Helped', style: AppType.small.copyWith(fontSize: 12)),
                    ],
                  ),
                ],
                if (multiDay && worked.isNotEmpty && missed.isNotEmpty) ...[
                  const SizedBox(height: Space.m),
                  Text(
                    'Not trained: ${missed.map((r) => r.word).join(', ')}.',
                    style: AppType.small.copyWith(color: Palette.slate),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _dot(Color c) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
}

class _MuscleChip extends StatelessWidget {
  const _MuscleChip({required this.muscle, required this.main, this.days});
  final MuscleGroup muscle;
  final bool main;

  /// In week and month views: on how many days it was a main muscle.
  final int? days;

  @override
  Widget build(BuildContext context) {
    final d = days;
    final text = d == null || d == 0 ? muscle.label : '${muscle.label} ×$d';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: 6),
      decoration: BoxDecoration(
        color: main ? const Color(0xFFD5402D) : const Color(0xFFF6D9D0),
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Text(
        text,
        style: AppType.small.copyWith(
          color: main ? Palette.onAccent : const Color(0xFF8A2A1A),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Calendar, with the Day / Week / Month switch
// ---------------------------------------------------------------------------

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.month,
    required this.range,
    required this.trainedDays,
    required this.period,
    required this.onRange,
    required this.onMonth,
    required this.onSelect,
  });

  final DateTime month;
  final ActivityRange range;
  final Set<DateTime> trainedDays;
  final PeriodSummary period;
  final ValueChanged<ActivityRange> onRange;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final inMonth = trainedDays.where((d) => d.year == month.year && d.month == month.month).length;
    final atCurrentMonth = month.year == now.year && month.month == now.month;

    Widget arrow(IconData icon, String tip, VoidCallback? onTap) => IconButton(
      onPressed: onTap,
      tooltip: tip,
      icon: Icon(icon),
      style: IconButton.styleFrom(
        backgroundColor: Palette.chalk,
        foregroundColor: Palette.slate,
        disabledForegroundColor: Palette.rule,
        minimumSize: const Size(40, 40),
      ),
    );

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(Space.l + 2, Space.l, Space.l + 2, Space.l + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Training days', style: AppType.heading)),
              _RangeSwitch(value: range, onChanged: onRange),
            ],
          ),
          const SizedBox(height: Space.s),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${DateFormat('MMMM yyyy').format(month)}: $inMonth '
                  '${inMonth == 1 ? 'day' : 'days'}',
                  style: AppType.small,
                ),
              ),
              arrow(
                Icons.chevron_left_rounded,
                'Previous month',
                () => onMonth(DateTime(month.year, month.month - 1)),
              ),
              const SizedBox(width: Space.xs),
              arrow(
                Icons.chevron_right_rounded,
                'Next month',
                atCurrentMonth ? null : () => onMonth(DateTime(month.year, month.month + 1)),
              ),
            ],
          ),
          const SizedBox(height: Space.m),
          TrainingCalendar(
            month: month,
            trainedDays: trainedDays,
            today: now,
            selected: range == ActivityRange.day ? period.start : null,
            weekBand: range == ActivityRange.week ? period.start : null,
            onSelect: onSelect,
          ),
          const SizedBox(height: Space.s),
          Text(switch (range) {
            ActivityRange.day => 'Tap a day to see it on the model.',
            ActivityRange.week => 'Tap any day to show its whole week on the model.',
            ActivityRange.month => 'The model shows everything trained this month.',
          }, style: AppType.small.copyWith(fontSize: 12)),
        ],
      ),
    );
  }
}

/// Small Day / Week / Month switch with a sliding white pill.
class _RangeSwitch extends StatelessWidget {
  const _RangeSwitch({required this.value, required this.onChanged});
  final ActivityRange value;
  final ValueChanged<ActivityRange> onChanged;

  static const _width = 62.0;

  @override
  Widget build(BuildContext context) {
    final index = ActivityRange.values.indexOf(value);
    return Container(
      height: 36,
      width: _width * ActivityRange.values.length + 6,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Palette.chalk,
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Stack(
        children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            left: index * _width,
            top: 0,
            bottom: 0,
            width: _width,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Palette.surface,
                borderRadius: BorderRadius.circular(Radii.control),
                boxShadow: Shadows.card,
              ),
            ),
          ),
          Positioned.fill(
            child: Row(
              children: [
                for (final r in ActivityRange.values)
                  Semantics(
                    button: true,
                    selected: r == value,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(r),
                      child: SizedBox(
                        width: _width,
                        child: Center(
                          child: Text(
                            r.label,
                            style: AppType.small.copyWith(
                              color: r == value ? Palette.slate : Palette.graphite,
                              fontWeight: r == value ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. What was done in the period
// ---------------------------------------------------------------------------

class _PeriodCard extends StatelessWidget {
  const _PeriodCard({required this.period, required this.onOpenDay});
  final PeriodSummary period;
  final ValueChanged<DateTime> onOpenDay;

  @override
  Widget build(BuildContext context) {
    return period.range == ActivityRange.day ? _dayDetail() : _dayList();
  }

  /// Day view: every exercise with its sets.
  Widget _dayDetail() {
    final d = period.days.isEmpty ? null : period.days.single;
    return SoftCard(
      padding: const EdgeInsets.all(Space.l + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(DateFormat('EEEE d MMMM').format(period.start), style: AppType.small),
          Text(d?.focus.label ?? 'Rest day', style: AppType.heading),
          const SizedBox(height: Space.s),
          if (d == null)
            Text(
              'Nothing logged. Use the Log tab in the gym, or count a set with the camera.',
              style: AppType.body,
            )
          else
            for (final item in d.items)
              Padding(
                padding: const EdgeInsets.only(top: Space.m),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ItemIcon(camera: item.fromCamera),
                    const SizedBox(width: Space.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.exercise.name, style: AppType.bodyStrong),
                          Text(
                            '${DateFormat('HH:mm').format(item.at)}. ${item.detail}',
                            style: AppType.small.copyWith(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  /// Week and month views: one row per training day; tap to open it.
  Widget _dayList() {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(Space.l + 2, Space.l + 2, Space.s, Space.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            period.range == ActivityRange.week ? 'This week\'s training' : 'This month\'s training',
            style: AppType.heading,
          ),
          if (period.days.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.s, right: Space.l, bottom: Space.m),
              child: Text('No training days in this period.', style: AppType.body),
            )
          else
            for (final d in period.days.reversed)
              InkWell(
                borderRadius: BorderRadius.circular(Radii.inner),
                onTap: () => onOpenDay(d.day),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.m),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: Column(
                          children: [
                            Text(
                              DateFormat('EEE').format(d.day),
                              style: AppType.small.copyWith(fontSize: 12),
                            ),
                            Text('${d.day.day}', style: AppType.figure),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.focus.label, style: AppType.bodyStrong),
                            Text(
                              d.items.map((i) => i.exercise.name).toSet().join(', '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.small.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: Palette.graphite),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _ItemIcon extends StatelessWidget {
  const _ItemIcon({required this.camera});
  final bool camera;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(color: Palette.chalk, shape: BoxShape.circle),
    child: Icon(
      camera ? Icons.videocam_outlined : Icons.fitness_center_rounded,
      size: 18,
      color: Palette.slate,
    ),
  );
}

// ---------------------------------------------------------------------------
// 4. Camera exercises
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Strength: every logged exercise, its trend and records
// ---------------------------------------------------------------------------

class _StrengthItem {
  _StrengthItem(this.exercise, this.sessions)
    : trend = overloadTrend(sessions),
      records = recordHistory(sessions);

  final GymExercise exercise;
  final List<StrengthSession> sessions;
  final OverloadTrend trend;
  final List<(StrengthSession, PersonalRecord)> records;

  DateTime get lastDay => sessions.last.day;
  bool get hasWeights => sessions.any((s) => s.hasWeights);
}

class _StrengthSection extends StatefulWidget {
  const _StrengthSection({required this.entries, required this.onOpen});
  final List<LogEntry> entries;
  final Future<void> Function(Widget screen) onOpen;

  @override
  State<_StrengthSection> createState() => _StrengthSectionState();
}

/// Lifts grouped by muscle group, each group folded; the one trained most
/// recently starts open.
class _StrengthSectionState extends State<_StrengthSection> {
  Set<GymCategory>? _open;

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final onOpen = widget.onOpen;
    final byExercise = <String, List<LogEntry>>{};
    for (final e in entries) {
      byExercise.putIfAbsent(e.exerciseId, () => []).add(e);
    }
    final items = [
      for (final MapEntry(key: id, value: list) in byExercise.entries)
        if (gymExerciseById(id) case final GymExercise ex) _StrengthItem(ex, sessionsFrom(list)),
    ]..sort((a, b) => b.lastDay.compareTo(a.lastDay));

    if (items.isEmpty) {
      return SoftCard(
        padding: const EdgeInsets.all(Space.xl),
        child: Text(
          'Log exercises with weight and reps in the Log tab. Each one gets its own '
          'progression chart, overload trend and personal records here.',
          style: AppType.body,
        ),
      );
    }

    final now = DateTime.now();
    final monthRecords = [
      for (final i in items)
        for (final r in i.records)
          if (r.$1.day.year == now.year && r.$1.day.month == now.month) r,
    ].length;
    final weighted = items.where((i) => i.trend.status != OverloadStatus.starting).toList();
    final progressing = weighted.where((i) => i.trend.status == OverloadStatus.progressing).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Records this month', style: AppType.small.copyWith(fontSize: 12)),
                    Row(
                      children: [
                        const Icon(Icons.emoji_events_rounded, color: Color(0xFFE0A31B), size: 22),
                        const SizedBox(width: 6),
                        Text('$monthRecords', style: AppType.title),
                      ],
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 40, color: Palette.rule),
              const SizedBox(width: Space.l),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Progressing', style: AppType.small.copyWith(fontSize: 12)),
                    if (weighted.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'None yet. Log weights twice to see trends.',
                          style: AppType.small.copyWith(color: Palette.slate),
                        ),
                      )
                    else
                      Text.rich(
                        TextSpan(
                          text: '$progressing',
                          style: AppType.title,
                          children: [
                            TextSpan(
                              text:
                                  ' of ${weighted.length} ${weighted.length == 1 ? 'lift' : 'lifts'}',
                              style: AppType.small,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.l),
        for (final g in groupLifts(items, (i) => i.exercise.category, (i) => i.lastDay)) ...[
          _StrengthGroup(
            category: g.category,
            items: g.items,
            open: (_open ??= {
              groupLifts(items, (i) => i.exercise.category, (i) => i.lastDay).first.category,
            }).contains(g.category),
            onToggle: () => setState(
              () =>
                  _open!.contains(g.category) ? _open!.remove(g.category) : _open!.add(g.category),
            ),
            onOpen: (item) => onOpen(ExerciseDetailScreen(exercise: item.exercise)),
          ),
          const SizedBox(height: Space.m),
        ],
      ],
    );
  }
}

/// Items grouped by [categoryOf], each group newest first, groups ordered by
/// their most recent item.
List<({GymCategory category, List<T> items})> groupLifts<T>(
  List<T> items,
  GymCategory Function(T) categoryOf,
  DateTime Function(T) lastDay,
) {
  final by = <GymCategory, List<T>>{};
  for (final i in items) {
    by.putIfAbsent(categoryOf(i), () => []).add(i);
  }
  final groups = [
    for (final MapEntry(key: c, value: list) in by.entries)
      (category: c, items: list..sort((a, b) => lastDay(b).compareTo(lastDay(a)))),
  ]..sort((a, b) => lastDay(b.items.first).compareTo(lastDay(a.items.first)));
  return groups;
}

/// One muscle group of lifts: a header with how many are progressing, and
/// the lifts when open.
class _StrengthGroup extends StatelessWidget {
  const _StrengthGroup({
    required this.category,
    required this.items,
    required this.open,
    required this.onToggle,
    required this.onOpen,
  });
  final GymCategory category;
  final List<_StrengthItem> items;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<_StrengthItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final progressing = items.where((i) => i.trend.status == OverloadStatus.progressing).length;
    final last = items.first.lastDay;
    final ago = dayOf(DateTime.now()).difference(dayOf(last)).inDays;
    final when = ago == 0
        ? 'today'
        : ago == 1
        ? 'yesterday'
        : ago < 7
        ? '$ago days ago'
        : DateFormat('d MMM').format(last);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftCard(
          onTap: onToggle,
          padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.m, Space.m),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Palette.highlight, shape: BoxShape.circle),
                child: Icon(categoryIcon(category), size: 20, color: Palette.accent),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(category.label, style: AppType.heading),
                    Text(
                      '${items.length} ${items.length == 1 ? 'lift' : 'lifts'}'
                      '${progressing > 0 ? ' · $progressing progressing' : ''} · last $when',
                      style: AppType.small,
                    ),
                  ],
                ),
              ),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(Icons.expand_more_rounded, color: Palette.graphite),
              ),
            ],
          ),
        ),
        if (open)
          for (final item in items) ...[
            const SizedBox(height: Space.s),
            Padding(
              padding: const EdgeInsets.only(left: Space.m),
              child: _StrengthRow(item: item, onTap: () => onOpen(item)),
            ),
          ],
      ],
    );
  }
}

class _StrengthRow extends StatelessWidget {
  const _StrengthRow({required this.item, required this.onTap});
  final _StrengthItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The latest session with weights, so a later entry logged without sets
    // doesn't hide them; for bodyweight moves, the latest reps.
    final last = item.sessions.lastWhere((s) => s.hasWeights, orElse: () => item.sessions.last);
    final top = last.topSet;
    final e1 = last.bestOneRepMax;
    final reps = item.sessions
        .lastWhere((s) => s.sets.any((x) => x.reps != null), orElse: () => item.sessions.last)
        .sets
        .map((s) => s.reps)
        .whereType<int>()
        .toList();
    final times = '${item.sessions.length} ${item.sessions.length == 1 ? 'time' : 'times'}';
    final subtitle = top != null
        ? 'Last: ${top.text}${e1 == null ? '' : ', est. 1RM ${formatWeight(e1.roundToDouble())}'}'
        : item.sessions.last.sets.any((x) => x.seconds != null || x.meters != null)
        ? 'Last: ${item.sessions.last.sets.map((x) => x.text).join(', ')}. Logged $times'
        : reps.isNotEmpty
        ? 'Last: ${reps.join(', ')} reps. Logged $times'
        : 'Logged $times, no weights';
    final values = [
      for (final s in item.sessions)
        if ((s.bestOneRepMax ?? s.topSet?.weightKg) case final double v) v,
    ];
    final (chipText, chipColor) = switch (item.trend.status) {
      OverloadStatus.progressing || OverloadStatus.holding
          when (item.trend.changePercent ?? 0) > 0 =>
        ('+${item.trend.changePercent!.toStringAsFixed(0)}%', Palette.accent),
      OverloadStatus.stalled => ('Stalled', const Color(0xFFC98A12)),
      OverloadStatus.dropping => ('Dropping', Palette.fault),
      OverloadStatus.starting => ('New', Palette.graphite),
      _ => ('Holding', Palette.graphite),
    };

    return SoftCard(
      onTap: onTap,
      radius: Radii.inner,
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.m, Space.m),
      child: Row(
        children: [
          ExerciseIcon(item.exercise, size: 40),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(item.exercise.name, style: AppType.bodyStrong)),
                    if (item.records.isNotEmpty) ...[
                      const SizedBox(width: Space.s),
                      const Icon(Icons.emoji_events_rounded, size: 15, color: Color(0xFFE0A31B)),
                      Text(
                        '${item.records.length}',
                        style: AppType.small.copyWith(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ],
                ),
                Text(subtitle, style: AppType.small.copyWith(fontSize: 12)),
              ],
            ),
          ),
          if (values.length >= 2) ...[
            SizedBox(
              width: 64,
              height: 30,
              child: CustomPaint(painter: _MiniTrendPainter(values, chipColor)),
            ),
            const SizedBox(width: Space.m),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.s, vertical: 4),
            decoration: BoxDecoration(
              color: chipColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(Radii.control),
            ),
            child: Text(
              chipText,
              style: AppType.small.copyWith(
                fontSize: 12,
                color: chipColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: Palette.graphite),
        ],
      ),
    );
  }
}

class _MiniTrendPainter extends CustomPainter {
  _MiniTrendPainter(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    var lo = values.reduce((a, b) => a < b ? a : b);
    var hi = values.reduce((a, b) => a > b ? a : b);
    if (hi - lo < 1) {
      lo -= 1;
      hi += 1;
    }
    double x(int i) => size.width * i / (values.length - 1);
    double y(double v) => 3 + (size.height - 6) * (1 - (v - lo) / (hi - lo));
    final path = Path()..moveTo(x(0), y(values[0]));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(Offset(x(values.length - 1), y(values.last)), 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MiniTrendPainter old) => old.values != values || old.color != color;
}

/// One camera exercise as a form coach: the latest score in the header, and
/// when open the thing to fix, depth, tempo, where form slips and the last
/// session set by set.
class _FormCard extends StatefulWidget {
  const _FormCard({required this.report, this.initiallyOpen = false});
  final FormReport report;
  final bool initiallyOpen;

  @override
  State<_FormCard> createState() => _FormCardState();
}

class _FormCardState extends State<_FormCard> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final fault = r.topFault;
    final depth = r.depthNow ?? r.depthBefore;
    return SoftCard(
      onTap: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _ScoreRing(score: r.latestScore, change: r.scoreChange),
              const SizedBox(width: Space.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.spec.name, style: AppType.heading),
                    Text(
                      '${r.sets} ${r.sets == 1 ? 'set' : 'sets'} · ${DateFormat('d MMM').format(r.last)}',
                      style: AppType.small,
                    ),
                  ],
                ),
              ),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(Icons.expand_more_rounded, color: Palette.graphite),
              ),
            ],
          ),
          if (_open) ...[
            const SizedBox(height: Space.l),
            if (r.lastSetReps.isNotEmpty) _RepStrip(reps: r.lastSetReps, slip: r.breakdownRep),
            const SizedBox(height: Space.m),
            Row(
              children: [
                if (depth != null)
                  Expanded(
                    child: _DepthGauge(
                      now: depth,
                      before: r.depthNow != null ? r.depthBefore : null,
                    ),
                  ),
                if (depth != null && r.averageRep != null) const SizedBox(width: Space.m),
                if (r.averageRep case final d?)
                  Expanded(
                    child: _MetricTile(
                      icon: Icons.timer_outlined,
                      value: '${(d.inMilliseconds / 1000).toStringAsFixed(1)}s',
                      label: 'per rep',
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Space.m),
            if (fault != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.s),
                decoration: BoxDecoration(
                  color: Palette.fault.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(Radii.inner),
                ),
                child: Row(
                  children: [
                    Icon(Icons.build_circle_outlined, size: 20, color: Palette.fault),
                    const SizedBox(width: Space.s),
                    Expanded(
                      child: Text(
                        fault.cue.replaceAll(RegExp(r'[.!]+$'), ''),
                        style: AppType.bodyStrong,
                      ),
                    ),
                    Text(
                      '${(100 * r.topFaultShare!).round()}%',
                      style: AppType.heading.copyWith(color: Palette.fault),
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Icon(Icons.verified_rounded, size: 20, color: Palette.accent2),
                  const SizedBox(width: Space.s),
                  Text('Clean form lately', style: AppType.bodyStrong),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// The form score as a ring, with its change underneath.
class _ScoreRing extends StatelessWidget {
  const _ScoreRing({this.score, this.change});
  final int? score;
  final int? change;

  @override
  Widget build(BuildContext context) {
    final s = score;
    return SizedBox(
      width: 60,
      height: 60,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: s == null ? 0 : s / 100,
              strokeWidth: 6,
              strokeCap: StrokeCap.round,
              color: (s ?? 0) >= 85 ? Palette.accent2 : Palette.accent,
              backgroundColor: Palette.inset,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s == null ? '–' : '$s', style: AppType.heading.copyWith(height: 1)),
              if (change != null && change != 0)
                Text(
                  '${change! > 0 ? '▲' : '▼'}${change!.abs()}',
                  style: AppType.small.copyWith(
                    fontSize: 10,
                    color: change! > 0 ? Palette.accent2 : Palette.graphite,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One dot per rep of the last set: full and clean, full with a fault, or
/// short. Where form slips shows at a glance.
class _RepStrip extends StatelessWidget {
  const _RepStrip({required this.reps, this.slip});
  final List<RepRecord> reps;
  final int? slip;

  @override
  Widget build(BuildContext context) {
    final good = Palette.accent2;
    final warn = Palette.fault;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final r in reps)
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: !r.full
                      ? Colors.transparent
                      : r.faultIds.isEmpty
                      ? good
                      : warn,
                  border: r.full ? null : Border.all(color: Palette.graphite, width: 2),
                ),
                child: Text(
                  '${r.index}',
                  style: AppType.small.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: r.full ? Colors.white : Palette.graphite,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.xs),
        Text(
          slip == null ? 'Last set, rep by rep' : 'Last set · form slips around rep $slip',
          style: AppType.small.copyWith(fontSize: 12),
        ),
      ],
    );
  }
}

/// Depth as a filled gauge, with last week's mark.
class _DepthGauge extends StatelessWidget {
  const _DepthGauge({required this.now, this.before});
  final int now;
  final int? before;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Space.m),
      decoration: BoxDecoration(
        color: Palette.inset,
        borderRadius: BorderRadius.circular(Radii.inner),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.straighten_rounded, size: 18, color: Palette.accent),
              const SizedBox(width: 6),
              Text('$now%', style: AppType.heading),
              if (before != null) ...[
                const SizedBox(width: 6),
                Text(
                  '${now >= before! ? '▲' : '▼'}${(now - before!).abs()}',
                  style: AppType.small.copyWith(
                    fontSize: 11,
                    color: now >= before! ? Palette.accent2 : Palette.graphite,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (now / 100).clamp(0.0, 1.0),
              minHeight: 8,
              color: Palette.accent,
              backgroundColor: Palette.surface,
            ),
          ),
          const SizedBox(height: 4),
          Text('depth', style: AppType.small.copyWith(fontSize: 12)),
        ],
      ),
    );
  }
}

/// A big number with an icon and a one-word label.
class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.icon, required this.value, required this.label});
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Space.m),
      decoration: BoxDecoration(
        color: Palette.inset,
        borderRadius: BorderRadius.circular(Radii.inner),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: Palette.accent),
              const SizedBox(width: 6),
              Text(value, style: AppType.heading),
            ],
          ),
          const SizedBox(height: 20),
          Text(label, style: AppType.small.copyWith(fontSize: 12)),
        ],
      ),
    );
  }
}
