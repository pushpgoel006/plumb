import 'package:deep_vision/data/workout_store.dart';
import 'package:deep_vision/gym/strength.dart';
import 'package:flutter_test/flutter_test.dart';

LogEntry entry(int day, List<(double?, int?)> sets, {int hour = 18}) => LogEntry(
  id: day * 100 + hour,
  exerciseId: 'bench_press',
  loggedAt: DateTime(2026, 11, day, hour),
  sets: [for (final (w, r) in sets) LogSet(weightKg: w, reps: r)],
);

StrengthSession session(int day, List<(double?, int?)> sets) =>
    sessionsFrom([entry(day, sets)]).single;

void main() {
  group('estimated 1RM', () {
    test('Epley formula, a single rep is its own max', () {
      expect(estimatedOneRepMax(const LogSet(weightKg: 60, reps: 10)), closeTo(80, 0.001));
      expect(estimatedOneRepMax(const LogSet(weightKg: 100, reps: 1)), 100);
    });

    test('needs both weight and reps', () {
      expect(estimatedOneRepMax(const LogSet(weightKg: 60)), isNull);
      expect(estimatedOneRepMax(const LogSet(reps: 10)), isNull);
    });
  });

  group('sessions', () {
    test('entries on the same day merge, days are ordered', () {
      final s = sessionsFrom([
        entry(5, [(65, 8)]),
        entry(3, [(60, 10)]),
        entry(5, [(67.5, 5)], hour: 19),
      ]);
      expect(s.map((e) => e.day.day), [3, 5]);
      expect(s.last.sets, hasLength(2));
      expect(s.last.topSet!.weightKg, 67.5);
      expect(s.last.volume, 65 * 8 + 67.5 * 5);
    });
  });

  group('overload trend', () {
    test('bench 60 then 65 is progressing', () {
      final t = overloadTrend([
        session(2, [(60, 8)]),
        session(9, [(65, 8)]),
      ]);
      expect(t.status, OverloadStatus.progressing);
      expect(t.changeKg, closeTo(65 * (1 + 8 / 30) - 60 * (1 + 8 / 30), 0.01));
      expect(t.message, contains('Overload is on track'));
    });

    test('three sessions without a new best is a stall', () {
      final t = overloadTrend([
        session(1, [(60, 8)]),
        session(3, [(65, 8)]),
        session(5, [(65, 7)]),
        session(7, [(65, 8)]),
        session(9, [(64, 8)]),
      ]);
      expect(t.status, OverloadStatus.stalled);
    });

    test('a big drop from recent sessions is flagged', () {
      final t = overloadTrend([
        session(1, [(70, 8)]),
        session(3, [(70, 8)]),
        session(5, [(60, 8)]),
      ]);
      expect(t.status, OverloadStatus.dropping);
    });

    test('one session is just the start', () {
      expect(
        overloadTrend([
          session(1, [(60, 8)]),
        ]).status,
        OverloadStatus.starting,
      );
    });

    test('weight without reps still counts', () {
      final t = overloadTrend([
        session(1, [(20, null)]),
        session(4, [(22.5, null)]),
      ]);
      expect(t.status, OverloadStatus.progressing);
      expect(t.changeKg, 2.5);
    });
  });

  group('personal records', () {
    final history = [
      session(1, [(60, 10), (60, 8)]),
      session(4, [(62.5, 8)]),
    ];

    test('a heavier weight is a record', () {
      final prs = newRecords(history, session(8, [(65, 6)]));
      expect(prs.map((p) => p.kind), contains(PrKind.heaviest));
      expect(prs.firstWhere((p) => p.kind == PrKind.heaviest).text, '65 kg × 6');
    });

    test('more reps at a weight already lifted is a record', () {
      final prs = newRecords(history, session(8, [(60, 12)]));
      expect(prs.map((p) => p.kind), contains(PrKind.repsAtWeight));
      expect(prs.map((p) => p.kind), isNot(contains(PrKind.heaviest)));
    });

    test('a lighter, easier session sets no records', () {
      expect(newRecords(history, session(8, [(50, 8)])), isEmpty);
    });

    test('the first weighted session is the baseline, not a record', () {
      expect(newRecords(const [], session(1, [(60, 10)])), isEmpty);
    });

    test('a second entry the same day only celebrates what is new', () {
      final earlier = entry(1, [(60, 8)]);
      final first = entry(8, [(65, 8)], hour: 18); // heaviest + 1RM + volume
      final second = entry(8, [(50, 5)], hour: 19); // nothing new
      final all = [earlier, first, second];
      expect(recordsFromNewEntry(all, first.id).map((r) => r.kind), contains(PrKind.heaviest));
      expect(
        recordsFromNewEntry(all, second.id).map((r) => r.kind),
        isNot(contains(PrKind.heaviest)),
      );
    });

    test('record history lists each record when it was set', () {
      final all = recordHistory([
        ...history,
        session(8, [(65, 8)]),
      ]);
      expect(
        all.where((r) => r.$1.day.day == 8).map((r) => r.$2.kind),
        containsAll([PrKind.heaviest, PrKind.oneRepMax]),
      );
    });
  });
}
