import 'package:coairence/data/models/pattern_tag.dart';
import 'package:coairence/ui/navigation/app_navigation.dart';
import 'package:coairence/ui/viewmodels/breath_page_provider.dart';
import 'package:coairence/ui/views/breathe_page.dart';
import 'package:coairence/ui/widgets/pattern_card.dart';
import 'package:coairence/ui/widgets/pattern_dock_sheet.dart';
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
      .setFilterTags(filter == null ? const [] : [filter]);
  await pushZoom<void>(context, (_) => const PatternLibraryPage());
}

/// Full-screen pattern picker.
class PatternLibraryPage extends ConsumerStatefulWidget {
  const PatternLibraryPage({super.key});

  @override
  ConsumerState<PatternLibraryPage> createState() => _PatternLibraryPageState();
}

class _PatternLibraryPageState extends ConsumerState<PatternLibraryPage> {
  final PatternDockSheetController _sheetController =
      PatternDockSheetController();

  @override
  Widget build(BuildContext context) {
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
                          // Keep the grid clear of the collapsed dock sheet.
                          padding: const EdgeInsets.fromLTRB(
                            16,
                            8,
                            16,
                            PatternDockSheet.collapsedHeight + 12,
                          ),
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
                              onShowDetails: () {
                                // The card's details button selects the
                                // pattern, lets the sheet run its
                                // change animation, then unrolls the new
                                // pattern's details.
                                ref
                                    .read(breathPageProvider.notifier)
                                    .updateSelectedPattern(pattern);
                                _sheetController.expandAfterPatternChange();
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: PatternDockSheet(
                controller: _sheetController,
                pattern: selectedPattern,
                onStart: () => startExercise(context, ref, selectedPattern),
              ),
            ),
          ),
        ],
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
