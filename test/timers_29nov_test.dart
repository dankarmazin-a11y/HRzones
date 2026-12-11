import 'package:flutter_test/flutter_test.dart';
import 'package:hrzones/live/live_activity.dart';
import 'package:hrzones/run/run_plan.dart';
import 'package:hrzones/workout/workout_session.dart';

import 'test_helpers.dart';

/// Owner (2026-11-29): the line jumped oddly on ±15 s; after a rest the lock
/// card kept "Rest" + Skip and counted up; a Skip on every timer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('+15 s fills the line and −15 s empties it (scale = the timer length)', () {
    final t = RunningTimer(
      kind: TimerKind.rest,
      total: 60,
      startedAt: DateTime.now().subtract(const Duration(seconds: 38)),
    );
    expect(t.fractionLeft, closeTo(22 / 60, 0.02));
    t.adjust(15); // 37 s left
    expect(t.fractionLeft, closeTo(37 / 60, 0.02), reason: 'was 37/75 – it barely moved');
    t.adjust(15);
    t.adjust(15); // 67 s left: more than the line holds → full, scale grows
    expect(t.fractionLeft, closeTo(1, 0.02));
    t.adjust(-15);
    t.adjust(-15);
    t.adjust(-15); // back to 22 s left
    expect(t.fractionLeft, closeTo(22 / 67, 0.02), reason: 'shrinks visibly instead of staying full');
  });

  test('the card has Skip for a hold too, and knows what to show after a rest', () async {
    final s = await testServices();
    final live = s.live as NoLiveActivity;
    await s.session.startEmpty();
    await s.session.addExercises([
      (await s.exercises.byId('Plank'))!,
      (await s.exercises.byId('Barbell_Bench_Press'))!,
    ]);
    final plank = s.session.active!.exercises.first;
    final bench = s.session.active!.exercises.last;
    while (bench.sets.length < 2) {
      s.session.addSet(bench);
    }
    s.session.startSetTimer(plank, plank.sets.first);
    expect(s.session.liveCard.actions, ['skipRest'], reason: 'Skip during a hold');
    live.onAction!('skipRest');
    expect(s.session.timer, isNull, reason: 'Skip on the card ends the hold');

    s.session.toggleDone(bench, bench.sets.first);
    expect(s.session.timer?.kind, TimerKind.rest);
    final card = s.session.liveCard;
    expect(card.actions, ['skipRest']);
    expect(card.after, isNotNull, reason: 'the phone switches to this when the rest runs out');
    expect(card.after!.actions, ['completeSet'], reason: 'the next bench set follows the one just ticked');
    expect(card.after!.countdownEnd, isNull);
    expect(card.toMap()['after'], isA<Map<String, Object?>>());
    await s.session.discard();
    await s.close();
  });

  test('a planned-run step can be skipped (it counts as a shorter lap)', () {
    const spec = PlanSpec(
      warmup: PlanStep(StepKind.warmup, byDistance: false, value: 300),
      repeats: 2,
      work: PlanStep(StepKind.work, byDistance: true, value: 400),
      recover: PlanStep(StepKind.recover, byDistance: false, value: 90),
    );
    final p = PlanRunner(spec);
    p.update(100, 40);
    expect(p.skip(100, 40), PlanEvent.nextStep);
    expect(p.current!.kind, StepKind.work);
    expect(p.laps.single.seconds, 40);
    expect(p.left(100, 40), 400, reason: 'the next step starts where the skip happened');
  });
}
