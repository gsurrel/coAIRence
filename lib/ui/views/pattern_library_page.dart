import 'package:coairence/data/models/breathing_pattern.dart';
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
                      : _PatternGrid(
                          patterns: patterns,
                          selectedPatternId: selectedPattern.id,
                          onSelect: (pattern) => ref
                              .read(breathPageProvider.notifier)
                              .updateSelectedPattern(pattern),
                          onShowDetails: (pattern) {
                            // The card's details button selects the pattern,
                            // lets the sheet run its change animation, then
                            // unrolls the new pattern's details.
                            ref
                                .read(breathPageProvider.notifier)
                                .updateSelectedPattern(pattern);
                            _sheetController.expandAfterPatternChange();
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

/// The pattern grid.
///
/// Grid first shows cheap skeleton cards until the route's transition
/// is over, then cross-fades to the real cards.
class _PatternGrid extends StatefulWidget {
  const _PatternGrid({
    required this.patterns,
    required this.selectedPatternId,
    required this.onSelect,
    required this.onShowDetails,
  });

  final List<BreathingPattern> patterns;
  final String selectedPatternId;
  final ValueChanged<BreathingPattern> onSelect;
  final ValueChanged<BreathingPattern> onShowDetails;

  @override
  State<_PatternGrid> createState() => _PatternGridState();
}

class _PatternGridState extends State<_PatternGrid> {
  bool _transitionSettled = false;
  Animation<double>? _listenedAnimation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_transitionSettled) return;

    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      // Initial route (no transition to wait for) or already settled.
      _transitionSettled = true;
      return;
    }

    _listenedAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _listenedAnimation = animation..addStatusListener(_onRouteAnimationStatus);
  }

  void _onRouteAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _listenedAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _listenedAnimation = null;
    if (mounted) setState(() => _transitionSettled = true);
  }

  @override
  void dispose() {
    _listenedAnimation?.removeStatusListener(_onRouteAnimationStatus);
    super.dispose();
  }

  static const _gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 320,
    childAspectRatio: 0.45,
    crossAxisSpacing: 16,
    mainAxisSpacing: 16,
  );

  EdgeInsets _padding(BuildContext context) => const EdgeInsets.fromLTRB(
    16,
    8,
    16,
    PatternDockSheet.collapsedHeight + 12,
  );

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: _transitionSettled
          ? KeyedSubtree(
              key: const ValueKey('pattern-grid'),
              child: _buildGrid(context),
            )
          : KeyedSubtree(
              key: const ValueKey('pattern-grid-skeleton'),
              child: _buildSkeleton(context),
            ),
    );
  }

  Widget _buildGrid(BuildContext context) => GridView.builder(
    padding: _padding(context),
    gridDelegate: _gridDelegate,
    itemCount: widget.patterns.length,
    itemBuilder: (context, index) {
      final pattern = widget.patterns[index];
      return PatternCard(
        key: ValueKey(pattern.id),
        pattern: pattern,
        isSelected: pattern.id == widget.selectedPatternId,
        onTap: () => widget.onSelect(pattern),
        onShowDetails: () => widget.onShowDetails(pattern),
      );
    },
  );

  /// Same layout as the real grid, but each cell is a plain decorated box so
  /// the first frames of the route transition cost almost nothing.
  Widget _buildSkeleton(BuildContext context) {
    final theme = Theme.of(context);
    return GridView.builder(
      padding: _padding(context),
      gridDelegate: _gridDelegate,
      itemCount: widget.patterns.length,
      itemBuilder: (context, index) => DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.25,
          ),
          borderRadius: BorderRadius.circular(16),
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
