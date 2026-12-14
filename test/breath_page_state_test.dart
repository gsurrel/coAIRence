import 'package:coairence/data/models/breath_step.dart';
import 'package:coairence/data/models/breathing_pattern.dart';
import 'package:coairence/ui/viewmodels/breath_page_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final pattern = BreathingPattern(
    id: 'test',
    name: 'Test',
    shortDescription: '',
    detailedDescription: '',
    steps: [BreathStep(breathTo: 1, duration: const Duration(seconds: 10))],
    mechanism: '',
    scientificBasis: '',
    sources: const [],
  );

  BreathPageState createState({
    ExerciseState exerciseState = const ExerciseReady(),
  }) {
    return BreathPageState(
      allPatterns: [pattern],
      filterTags: const [],
      patterns: [pattern],
      selectedPattern: pattern,
      exerciseState: exerciseState,
      targetDurationMinutes: 1,
      speedMultiplier: 1,
    );
  }

  group('BreathPageState', () {
    test('ready state is not exercising', () {
      final state = createState();

      expect(state.isExercising, isFalse);
      expect(state.exerciseState, isA<ExerciseReady>());
    });

    test('computes repetitions from target duration and cycle length', () {
      // 1 minute target / 10-second cycle = 6 repetitions.
      expect(createState().computedRepetitions, 6);
    });

    test('copyWith switching to running marks the exercise as active', () {
      final running = createState().copyWith(
        exerciseState: const ExerciseRunning(),
      );

      expect(running.isExercising, isTrue);
      expect(running.exerciseState, isA<ExerciseRunning>());
    });

    test('ExerciseReady and ExerciseRunning are distinct sealed states', () {
      expect(const ExerciseReady(), isA<ExerciseState>());
      expect(const ExerciseRunning(), isA<ExerciseState>());
      expect(ExerciseReady, isNot(ExerciseRunning));
    });
  });
}
