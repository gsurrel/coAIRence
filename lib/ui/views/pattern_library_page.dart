import 'dart:async';

import 'package:coairence/data/models/breathing_pattern.dart';
import 'package:coairence/data/models/pattern_tag.dart';
import 'package:coairence/ui/navigation/app_navigation.dart';
import 'package:coairence/ui/viewmodels/breath_page_provider.dart';
import 'package:coairence/ui/views/breathe_page.dart';
import 'package:coairence/ui/widgets/pattern_card.dart';
import 'package:coairence/ui/widgets/pattern_details_sheet.dart';
import 'package:coairence/ui/widgets/pattern_tag_icon.dart';
import 'package:coairence/ui/widgets/shader_route_backdrop.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the pattern library as a pushed route, optionally pre-filtered.
Future<void> openPatternLibrary(
  BuildContext context,
  WidgetRef ref, {
  PatternTag? filter,
}) async {
  ref
      .read(breathPageProvider.notifier)
      .setFilterTags(
        filter == null ? const [] : [filter],
      );
  await pushZoom<void>(context, (_) => const PatternLibraryPage());
}

/// Full-screen pattern picker.
class PatternLibraryPage extends ConsumerWidget {
  const PatternLibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(breathPageProvider);
    final patterns = state.patterns;
    final selectedPattern = state.selectedPattern;
    final activeFilter = state.filterTags.firstOrNull;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Choose a pattern'),
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: ShaderRouteBackdrop()),
          SafeArea(
            child: Column(
              children: [
                // Room for the transparent app bar that overlays the backdrop.
                const SizedBox(height: kToolbarHeight),
                _FilterBar(
                  activeFilter: activeFilter,
                  onSelect: (tag) {
                    ref
                        .read(breathPageProvider.notifier)
                        .setFilterTags(activeFilter == tag ? const [] : [tag]);
                  },
                ),
                Expanded(
                  child: patterns.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'No patterns match this filter.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 320,
                                childAspectRatio: 0.45,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: 16,
                              ),
                          itemCount: patterns.length,
                          itemBuilder: (context, index) {
                            final pattern = patterns[index];
                            return PatternCard(
                              key: ValueKey(pattern.id),
                              pattern: pattern,
                              isSelected: pattern.id == selectedPattern.id,
                              onTap: () => ref
                                  .read(breathPageProvider.notifier)
                                  .updateSelectedPattern(pattern),
                              onShowDetails: () =>
                                  _showDetails(context, ref, pattern),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _StartBar(
        pattern: selectedPattern,
        onStart: () => startExercise(context, ref, selectedPattern),
      ),
    );
  }

  void _showDetails(
    BuildContext context,
    WidgetRef ref,
    BreathingPattern pattern,
  ) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => PatternDetailsSheet(
          pattern: pattern,
          onStart: () {
            ref
                .read(breathPageProvider.notifier)
                .updateSelectedPattern(pattern);
            Navigator.pop(sheetContext);
            unawaited(startExercise(context, ref, pattern));
          },
        ),
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.activeFilter, required this.onSelect});

  final PatternTag? activeFilter;
  final ValueChanged<PatternTag> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        spacing: 8,
        children: [
          for (final tag in PatternTag.values)
            PatternTagIcon(
              tag,
              expanded: activeFilter == tag,
              onTap: () => onSelect(tag),
            ),
        ],
      ),
    );
  }
}

/// Persistent action bar that starts the selected pattern.
class _StartBar extends StatelessWidget {
  const _StartBar({required this.pattern, required this.onStart});

  final BreathingPattern pattern;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Icon(
              pattern.icon,
              color: pattern.accentColor ?? theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Column(
                  key: ValueKey(pattern.id),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Ready to breathe',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      pattern.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start'),
              onPressed: onStart,
            ),
          ],
        ),
      ),
    );
  }
}
