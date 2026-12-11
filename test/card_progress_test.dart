import 'package:flutter_test/flutter_test.dart';
import 'package:hrzones/workout/workout_session.dart';

import 'test_helpers.dart';

/// Owner (2026-12-11): the lock card kept the first exercise's name because a
/// set there was left unticked, while the workout had moved on.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the card follows the set ticked last, not the first unticked set', () async {
    final s = await testServices();
    await s.session.startEmpty();
    await s.session.addExercises([
      (await s.exercises.byId('Barbell_Bench_Press'))!,
      (await s.exercises.byId('Pullups'))!,
    ]);
    final bench = s.session.active!.exercises.first;
    final squat = s.session.active!.exercises.last;
    for (final e in [bench, squat]) {
      while (e.sets.length < 2) {
        s.session.addSet(e);
      }
    }
    s.session.toggleDone(bench, bench.sets.first);
    s.session.stopTimer();
    expect(s.session.currentSet?.$2, bench.sets[1]);

    // bench set 2 left unticked – the workout moves on to the squat
    s.session.toggleDone(squat, squat.sets.first);
    s.session.stopTimer();
    expect(s.session.currentSet?.$1, squat, reason: 'follows the last ticked set');
    expect(s.session.liveCard.title, squat.exercise.name);

    s.session.toggleDone(squat, squat.sets[1]);
    s.session.stopTimer();
    expect(s.session.currentSet?.$2, bench.sets[1], reason: 'then back to what is still open');
    await s.session.discard();
    await s.close();
  });
}
