import 'package:coairence/data/models/achievement.dart';
import 'package:coairence/data/models/breathing_pattern.dart';
import 'package:coairence/data/models/pattern_tag.dart';
import 'package:coairence/data/services/breathe_service.dart';
import 'package:coairence/ui/viewmodels/data_providers.dart';
import 'package:coairence/ui/viewmodels/home_page_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final breatheServiceProvider = Provider<BreatheService>(
  (ref) => BreatheService(ref.watch(breatheRepositoryProvider)),
);

/// The exercise page is either waiting for the user to start, or running.
sealed class ExerciseState {
  const ExerciseState();
}

/// The pre-start screen is visible and the user can configure the exercise.
final class ExerciseReady extends ExerciseState {
  const ExerciseReady();
}

/// The breathing guide is running and the system back gesture aborts it.
final class ExerciseRunning extends ExerciseState {
  const ExerciseRunning();
}

/// Derived number of cycles for [pattern] based on the target duration and
/// playback speed. Always at least 1.
int computeRepetitions({
  required BreathingPattern pattern,
  required int targetDurationMinutes,
  required double speedMultiplier,
}) {
  final cycleMs = pattern.totalDuration.inMilliseconds;
  if (cycleMs <= 0) return 1;

  final effectiveSpeed = speedMultiplier > 0 ? speedMultiplier : 1.0;
  final targetMs = targetDurationMinutes * 60 * 1000;

  // At higher speeds, each cycle takes less real-time, so we fit more cycles.
  // Real time per cycle = cycleMs / effectiveSpeed
  final reps = (targetMs * effectiveSpeed / cycleMs).round();
  return reps < 1 ? 1 : reps;
}

/// Immutable snapshot of the breathe page's state.
class BreathPageState {
  const BreathPageState({
    required this.allPatterns,
    required this.filterTags,
    required this.patterns,
    required this.selectedPattern,
    required this.exerciseState,
    required this.targetDurationMinutes,
    required this.speedMultiplier,
  });

  final List<BreathingPattern> allPatterns;
  final List<PatternTag> filterTags;
  final List<BreathingPattern> patterns;
  final BreathingPattern selectedPattern;
  final ExerciseState exerciseState;

  /// Target exercise duration in minutes (user-selected via slider).
  final int targetDurationMinutes;

  /// Playback-speed multiplier applied to the pattern's step durations.
  final double speedMultiplier;

  bool get isExercising => exerciseState is ExerciseRunning;

  /// Derived number of cycles based on the selected pattern, the target
  /// duration and the playback speed. Always at least 1.
  int get computedRepetitions => computeRepetitions(
    pattern: selectedPattern,
    targetDurationMinutes: targetDurationMinutes,
    speedMultiplier: speedMultiplier,
  );

  BreathPageState copyWith({
    List<BreathingPattern>? allPatterns,
    List<PatternTag>? filterTags,
    List<BreathingPattern>? patterns,
    BreathingPattern? selectedPattern,
    ExerciseState? exerciseState,
    int? targetDurationMinutes,
    double? speedMultiplier,
  }) => BreathPageState(
    allPatterns: allPatterns ?? this.allPatterns,
    filterTags: filterTags ?? this.filterTags,
    patterns: patterns ?? this.patterns,
    selectedPattern: selectedPattern ?? this.selectedPattern,
    exerciseState: exerciseState ?? this.exerciseState,
    targetDurationMinutes: targetDurationMinutes ?? this.targetDurationMinutes,
    speedMultiplier: speedMultiplier ?? this.speedMultiplier,
  );
}

final breathPageProvider =
    NotifierProvider<BreathPageNotifier, BreathPageState>(
      BreathPageNotifier.new,
    );

class BreathPageNotifier extends Notifier<BreathPageState> {
  BreatheService get _service => ref.read(breatheServiceProvider);

  /// Extracts the recommended duration from a pattern in whole minutes,
  /// clamped to valid slider bounds. Falls back to 5 min if unset or invalid.
  int _durationFromPattern(BreathingPattern pattern) {
    final recommended = pattern.recommendedDuration;
    if (recommended.inMinutes <= 0) return 5;
    return recommended.inMinutes.clamp(2, 30);
  }

  @override
  BreathPageState build() {
    final allPatterns = _service.fetchAllPatterns();

    // Safely extract lastPattern from the AsyncValue.
    // Returns null if still loading, errored, or genuinely no last pattern.
    final lastPattern = ref.watch(homePageProvider).value?.lastPattern;

    final initialPattern =
        lastPattern != null && allPatterns.any((p) => p.id == lastPattern.id)
        ? lastPattern
        : allPatterns.first;

    return BreathPageState(
      allPatterns: allPatterns,
      filterTags: const [],
      patterns: allPatterns,
      selectedPattern: initialPattern,
      exerciseState: const ExerciseReady(),
      targetDurationMinutes: _durationFromPattern(initialPattern),
      speedMultiplier: 1,
    );
  }

  /// Transitions from [ExerciseReady] to [ExerciseRunning].
  void startExercise() {
    if (state.exerciseState is ExerciseRunning) return;
    state = state.copyWith(exerciseState: const ExerciseRunning());
  }

  /// Transitions back to [ExerciseReady], whether the exercise completed or
  /// was aborted. Does nothing when no exercise is running.
  void finishExercise() {
    if (state.exerciseState is ExerciseReady) return;
    state = state.copyWith(exerciseState: const ExerciseReady());
  }

  /// Select a pattern by identity. Works correctly regardless of current filter.
  /// Resets target duration to the new pattern's recommended duration.
  void updateSelectedPattern(BreathingPattern pattern) {
    state = state.copyWith(
      selectedPattern: pattern,
      targetDurationMinutes: _durationFromPattern(pattern),
    );
  }

  void setFilterTags(List<PatternTag> tags) {
    final filtered = tags.isEmpty
        ? state.allPatterns
        : state.allPatterns.where((p) => p.tags.any(tags.contains)).toList();

    // Keep the current selection as-is, even if it's no longer in the filtered list.
    state = state.copyWith(filterTags: tags, patterns: filtered);
  }

  void setTargetDurationMinutes(int value) {
    state = state.copyWith(targetDurationMinutes: value);
  }

  void setSpeedMultiplier(double value) {
    state = state.copyWith(speedMultiplier: value);
  }

  /// Logs the just-finished exercise for [pattern], refreshes derived profile
  /// data, and returns to the pre-start view.
  ///
  /// The pattern is passed explicitly by the exercise route instead of being
  /// read from the shared selectedPattern field, so logging can never follow a stale
  /// selection. Returns any achievements newly unlocked by this session, so
  /// the caller can show a notification, so it stays out of the notifier.
  Future<List<AchievementDefinition>> completeExercise(
    BreathingPattern pattern,
  ) async {
    final safeSpeed = state.speedMultiplier > 0 ? state.speedMultiplier : 1.0;
    final repetitions = computeRepetitions(
      pattern: pattern,
      targetDurationMinutes: state.targetDurationMinutes,
      speedMultiplier: state.speedMultiplier,
    );

    final profileService = ref.read(profileServiceProvider);
    final newlyUnlocked = await profileService.logSession(
      patternId: pattern.id,
      duration: Duration(
        milliseconds:
            (pattern.totalDuration.inMilliseconds * repetitions / safeSpeed)
                .round(),
      ),
      cyclesCompleted: repetitions,
    );

    ref.invalidateProfileData();
    finishExercise();

    return newlyUnlocked;
  }

  /// Aborts the exercise currently in progress, if any, without logging it
  /// to the database, and returns to the pre-start view.
  void abortExercise() => finishExercise();
}
