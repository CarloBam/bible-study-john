import 'package:bible_study/models/study_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocalStudyProgressController', () {
    test('m1Development starts on group day 3 with all four tile states', () {
      final controller = LocalStudyProgressController.m1Development();
      addTearDown(controller.dispose);

      expect(controller.groupCalendarDay, 3);
      expect(controller.unlockedCount, 3);
      expect(controller.completedCount, 1);
      expect(controller.nextStudyNumber, 2);
      expect(controller.catchUpCount, 1);
      expect(controller.journeyState, StudyJourneyState.active);

      expect(controller.statusForStudy(1), StudyTileStatus.done);
      expect(controller.statusForStudy(2), StudyTileStatus.missed);
      expect(controller.statusForStudy(3), StudyTileStatus.today);
      expect(controller.statusForStudy(4), StudyTileStatus.locked);
      expect(controller.statusForStudy(25), StudyTileStatus.locked);
    });

    test('enforces sequential catch-up and transitions to caughtUp', () {
      final controller = LocalStudyProgressController.m1Development();
      addTearDown(controller.dispose);

      // Cannot repeat Day 1 or skip ahead to Day 3 or locked Day 4.
      expect(controller.markStudyDone(1), isFalse);
      expect(controller.markStudyDone(3), isFalse);
      expect(controller.markStudyDone(4), isFalse);

      // Complete Day 2 (catch up).
      expect(controller.markStudyDone(2), isTrue);
      expect(controller.completedCount, 2);
      expect(controller.nextStudyNumber, 3);
      expect(controller.catchUpCount, 0);
      expect(controller.statusForStudy(2), StudyTileStatus.done);
      expect(controller.statusForStudy(3), StudyTileStatus.today);

      // Complete Day 3 (today).
      expect(controller.markStudyDone(3), isTrue);
      expect(controller.completedCount, 3);
      expect(controller.nextStudyNumber, isNull);
      expect(controller.journeyState, StudyJourneyState.caughtUp);
      expect(controller.statusForStudy(3), StudyTileStatus.done);
      expect(controller.statusForStudy(4), StudyTileStatus.locked);
    });

    test('represents beforeStart, complete, and closed states', () {
      final schedule = StudyGroupSchedule(
        startsAt: DateTime(2026, 6, 1),
        closesAt: DateTime(2026, 7, 15),
      );

      final beforeStart = LocalStudyProgressController(
        schedule: schedule,
        clock: FixedStudyClock(DateTime(2026, 5, 31)),
        initialCompletedCount: 0,
      );
      addTearDown(beforeStart.dispose);
      expect(beforeStart.journeyState, StudyJourneyState.beforeStart);
      expect(beforeStart.unlockedCount, 0);
      expect(beforeStart.statusForStudy(1), StudyTileStatus.locked);

      final complete = LocalStudyProgressController(
        schedule: schedule,
        clock: FixedStudyClock(DateTime(2026, 6, 25)),
        initialCompletedCount: 25,
      );
      addTearDown(complete.dispose);
      expect(complete.journeyState, StudyJourneyState.complete);
      expect(complete.nextStudyNumber, isNull);
      expect(complete.statusForStudy(25), StudyTileStatus.done);

      final closed = LocalStudyProgressController(
        schedule: schedule,
        clock: FixedStudyClock(DateTime(2026, 7, 15)),
        initialCompletedCount: 10,
      );
      addTearDown(closed.dispose);
      expect(closed.journeyState, StudyJourneyState.closed);
      expect(closed.nextStudyNumber, isNull);
      expect(closed.canMarkDone(11), isFalse);
      expect(closed.statusForStudy(10), StudyTileStatus.done);
      expect(closed.statusForStudy(11), StudyTileStatus.missed);
    });
  });
}
