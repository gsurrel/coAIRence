import 'dart:async';

import 'package:coairence/data/models/breathing_pattern.dart';
import 'package:coairence/data/services/breath_cue_service.dart';
import 'package:coairence/ui/navigation/app_navigation.dart';
import 'package:coairence/ui/viewmodels/breath_page_provider.dart';
import 'package:coairence/ui/widgets/breath_guide.dart';
import 'package:coairence/ui/widgets/breath_pattern_backdrop.dart';
import 'package:coairence/ui/widgets/exercise_config_controls.dart';
import 'package:coairence/ui/widgets/pattern_dock_sheet.dart';
import 'package:coairence/ui/widgets/shader_route_backdrop.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the exercise route for [pattern].
///
/// The shared selection is written to [breathPageProvider] here — a
/// user-gesture callback — and never inside the exercise page's build
/// lifecycle, which would throw "tried to modify a provider while the widget
/// tree was building".
Future<void> startExercise(
  BuildContext context,
  WidgetRef ref,
  BreathingPattern pattern,
) async {
  ref.read(breathPageProvider.notifier).updateSelectedPattern(pattern);
  await pushZoom<void>(context, (_) => BreathePage(pattern: pattern));
}

/// The exercise route.
@immutable
class BreathePage extends ConsumerStatefulWidget {
  const BreathePage({required this.pattern, super.key});

  final BreathingPattern pattern;

  @override
  ConsumerState<BreathePage> createState() => _BreathePageState();
}

class _BreathePageState extends ConsumerState<BreathePage> {
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(breathPageProvider);
    final notifier = ref.read(breathPageProvider.notifier);
    final pattern = widget.pattern;
    final repetitions = computeRepetitions(
      pattern: pattern,
      targetDurationMinutes: state.targetDurationMinutes,
      speedMultiplier: state.speedMultiplier,
    );

    return PopScope(
      // While an exercise is running, swallow the back navigation so we can
      // abort it ourselves instead of letting the route pop underneath it.
      canPop: switch (state.exerciseState) {
        ExerciseReady() => true,
        ExerciseRunning() => false,
      },
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(ref.read(breathCueServiceProvider).stop());
        notifier.abortExercise();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        body: Stack(
          children: [
            const Positioned.fill(child: ShaderRouteBackdrop()),
            Positioned.fill(child: BreathPatternBackdrop(pattern: pattern)),
            SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: 'Back',
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 500),
                        child: switch (state.exerciseState) {
                          ExerciseReady() => _PreStartOverlay(
                            key: const ValueKey('pre-start'),
                            pattern: pattern,
                            targetDurationMinutes: state.targetDurationMinutes,
                            onTargetDurationChanged:
                                notifier.setTargetDurationMinutes,
                            speedMultiplier: state.speedMultiplier,
                            onSpeedMultiplierChanged:
                                notifier.setSpeedMultiplier,
                            computedRepetitions: repetitions,
                            onStart: notifier.startExercise,
                          ),
                          ExerciseRunning() => BreathGuide(
                            key: const ValueKey('exercise'),
                            pattern: pattern,
                            totalRepetitions: repetitions,
                            speedMultiplier: state.speedMultiplier,
                            showBackdrop: false,
                            onExerciseCompleted: () async {
                              final messenger = ScaffoldMessenger.of(context);

                              unawaited(
                                ref.read(breathCueServiceProvider).stop(),
                              );

                              final newlyUnlocked = await notifier
                                  .completeExercise(pattern);

                              if (newlyUnlocked.isNotEmpty) {
                                final message = newlyUnlocked.length == 1
                                    ? 'Achievement unlocked: '
                                          '${newlyUnlocked.first.title}'
                                    : '${newlyUnlocked.length} achievements '
                                          'unlocked: '
                                          '${newlyUnlocked.map((achievement) => achievement.title).join(', ')}';

                                final iconToShow = newlyUnlocked.length == 1
                                    ? newlyUnlocked.first.icon
                                    : Icons.emoji_events;

                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Row(
                                      spacing: 12,
                                      children: [
                                        Icon(iconToShow, size: 24),
                                        Expanded(child: Text(message)),
                                      ],
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreStartOverlay extends StatelessWidget {
  const _PreStartOverlay({
    required this.pattern,
    required this.targetDurationMinutes,
    required this.onTargetDurationChanged,
    required this.speedMultiplier,
    required this.onSpeedMultiplierChanged,
    required this.computedRepetitions,
    required this.onStart,
    super.key,
  });

  final BreathingPattern pattern;
  final int targetDurationMinutes;
  final ValueChanged<int> onTargetDurationChanged;
  final double speedMultiplier;
  final ValueChanged<double> onSpeedMultiplierChanged;
  final int computedRepetitions;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: ExerciseConfigControls(
                  targetDurationMinutes: targetDurationMinutes,
                  onTargetDurationChanged: onTargetDurationChanged,
                  speedMultiplier: speedMultiplier,
                  onSpeedMultiplierChanged: onSpeedMultiplierChanged,
                  computedRepetitions: computedRepetitions,
                ),
              ),
            ),
          ),
          PatternDockSheet(
            pattern: pattern,
            onStart: onStart,
            // Bound the sheet to the space actually available above the
            // system navigation, so it never overflows on short screens.
            maxHeight: constraints.maxHeight * 0.9,
          ),
        ],
      ),
    );
  }
}
