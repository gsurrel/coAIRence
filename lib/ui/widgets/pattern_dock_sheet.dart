import 'dart:async';

import 'package:coairence/data/models/breathing_pattern.dart';
import 'package:coairence/data/models/source.dart';
import 'package:coairence/ui/theme/pattern_tag_style.dart';
import 'package:coairence/ui/widgets/breath_mode_legend.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Controls a [PatternDockSheet] from outside its widget subtree.
class PatternDockSheetController {
  /// Attached by the sheet state; nullable so a detached (disposed) sheet
  /// simply makes expand/collapse a no-op.
  _PatternDockSheetState? _state;

  void expand() => _state?._expand();
  void collapse() => _state?._collapse();
}

/// Bottom sheet that merges the "ready to breathe" start bar with the full
/// pattern details.
///
/// Collapsed, it shows exactly what the old start bar showed: the pattern
/// symbol, the "Ready to breathe" label, the pattern name and the Start
/// button. Dragging it up (or tapping the header) reveals the complete
/// pattern details — description, mechanism, research, benefits, tips,
/// safety notes and sources.
///
/// When the selected pattern changes, the sheet goes back down, swaps its
/// content, and pops its header so the change is noticeable.
class PatternDockSheet extends StatefulWidget {
  const PatternDockSheet({
    required this.pattern,
    required this.onStart,
    this.controller,
    this.maxHeight,
    super.key,
  });

  final BreathingPattern pattern;
  final VoidCallback onStart;
  final PatternDockSheetController? controller;

  /// Upper bound for the expanded height. Defaults to 90% of the screen
  /// height; parents that constrain the sheet to a smaller area (like the
  /// exercise page) pass their own bound so the sheet can never overflow.
  final double? maxHeight;

  /// Height of the collapsed header. Parents pad scrollable content that
  /// scrolls underneath the docked sheet with this value.
  static const double collapsedHeight = 96;

  /// Fraction of the available height used when fully expanded.
  static const double _expandFraction = 0.9;

  @override
  State<PatternDockSheet> createState() => _PatternDockSheetState();
}

class _PatternDockSheetState extends State<PatternDockSheet>
    with TickerProviderStateMixin {
  late final AnimationController _expandController;
  late final AnimationController _popController;
  late final Animation<double> _popScale;

  /// Pixels between the collapsed and the expanded height; refreshed on
  /// every build so drags always map 1:1 to finger movement.
  double _dragRange = 1;

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
      value: 1,
    );
    _popScale = Tween<double>(begin: 0.94, end: 1).animate(
      CurvedAnimation(parent: _popController, curve: Curves.easeOutBack),
    );
    widget.controller?._state = this;
  }

  @override
  void didUpdateWidget(PatternDockSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pattern.id != oldWidget.pattern.id) {
      // Go down, swap the content, pop the header back.
      _collapse();
    }
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    _popController.dispose();
    _expandController.dispose();
    super.dispose();
  }

  static const Cubic _settleCurve = Curves.easeOutCubic;

  /// Animates to [target] (0 or 1) with a duration proportional to the
  /// remaining distance, so a short settle after a drag isn't sluggish.
  TickerFuture _settleTo(double target) {
    final distance = (target - _expandController.value).abs();
    final ms = (300 * distance).clamp(80, 300).round();
    return _expandController.animateTo(
      target,
      duration: Duration(milliseconds: ms),
      curve: _settleCurve,
    );
  }

  void _expand() {
    if (_expandController.value >= 1) return;
    unawaited(_settleTo(1));
  }

  void _collapse() {
    if (_expandController.value <= 0) {
      _pop();
      return;
    }
    unawaited(_settleTo(0).whenComplete(_pop));
  }

  void _pop() {
    if (!mounted) return;
    _popController.forward(from: 0);
  }

  void _toggle() => _expandController.value > 0.5 ? _collapse() : _expand();

  void _onDragStart(DragStartDetails details) {
    _expandController.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0; // + = finger moving down
    _expandController.value -= delta / _dragRange;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0; // px/s, + = down
    final bool open;
    if (velocity.abs() > 250) {
      open = velocity < 0; // a fling decides
    } else {
      open = _expandController.value > 0.5; // otherwise nearest state
    }
    unawaited(_settleTo(open ? 1 : 0));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedBuilder(
      animation: Listenable.merge([_expandController, _popController]),
      builder: (context, _) {
        // Linear on purpose: height must track the finger exactly.
        final expand = _expandController.value;

        final availableHeight =
            widget.maxHeight ??
            MediaQuery.sizeOf(context).height *
                PatternDockSheet._expandFraction;
        _dragRange = (availableHeight - PatternDockSheet.collapsedHeight).clamp(
          1.0,
          double.infinity,
        );
        final height = PatternDockSheet.collapsedHeight + _dragRange * expand;

        return Material(
          color: theme.colorScheme.surface,
          elevation: 8,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: height,
            child: Column(
              children: [
                _SheetHeader(
                  pattern: widget.pattern,
                  onStart: widget.onStart,
                  onToggle: _toggle,
                  onDragStart: _onDragStart,
                  onDragUpdate: _onDragUpdate,
                  onDragEnd: _onDragEnd,
                  popScale: _popScale,
                ),
                if (expand > 0.01)
                  Expanded(
                    child: Opacity(
                      opacity: expand,
                      child: _PatternDetailsList(pattern: widget.pattern),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.pattern,
    required this.onStart,
    required this.onToggle,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.popScale,
  });

  final BreathingPattern pattern;
  final VoidCallback onStart;
  final VoidCallback onToggle;
  final GestureDragStartCallback onDragStart;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;
  final Animation<double> popScale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      onVerticalDragStart: onDragStart,
      onVerticalDragUpdate: onDragUpdate,
      onVerticalDragEnd: onDragEnd,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: ScaleTransition(
                key: ValueKey(pattern.id),
                scale: popScale,
                child: Row(
                  children: [
                    Icon(
                      pattern.icon,
                      color: pattern.accentColor ?? theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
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
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Start'),
                      onPressed: onStart,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The expandable part of the sheet.
class _PatternDetailsList extends StatelessWidget {
  const _PatternDetailsList({required this.pattern});

  final BreathingPattern pattern;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            pattern.shortDescription,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 16),
          _RecommendedDurationRow(duration: pattern.recommendedDuration),
          const SizedBox(height: 16),
          Text(
            pattern.detailedDescription,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: pattern.tags
                .map(
                  (tag) => Chip(
                    label: Text(tag.name.toUpperCase()),
                    avatar: Icon(tag.icon, size: 16),
                    backgroundColor: tag.color(theme.colorScheme),
                    labelStyle: TextStyle(
                      color: tag.onColor(theme.colorScheme),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
                .toList(),
          ),
          if (pattern.hasSpecialBreathModes) ...[
            const SizedBox(height: 24),
            BreathModeLegend(
              modes: pattern.steps.map((step) => step.mode).toSet(),
            ),
          ],
          if (pattern.mechanism.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionHeader(
              icon: Icons.settings_suggest_outlined,
              label: 'How it works',
            ),
            const SizedBox(height: 8),
            Text(
              pattern.mechanism,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (pattern.scientificBasis.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionHeader(
              icon: Icons.science_outlined,
              label: 'What the research says',
            ),
            const SizedBox(height: 8),
            Text(
              pattern.scientificBasis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (pattern.benefits.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionHeader(
              icon: Icons.favorite_border,
              label: 'Benefits',
            ),
            const SizedBox(height: 8),
            _BulletList(
              items: pattern.benefits,
              bulletIcon: Icons.check_circle_outline,
              bulletColor: theme.colorScheme.primary,
            ),
          ],
          if (pattern.tips.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionHeader(icon: Icons.lightbulb_outline, label: 'Tips'),
            const SizedBox(height: 8),
            _BulletList(
              items: pattern.tips,
              bulletIcon: Icons.arrow_right,
              bulletColor: theme.colorScheme.onSurfaceVariant,
            ),
          ],
          if (pattern.contraindications.isNotEmpty) ...[
            _ContraindicationsCard(
              contraindications: pattern.contraindications,
            ),
          ],
          if (pattern.sources.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionHeader(
              icon: Icons.menu_book_outlined,
              label: 'Sources',
            ),
            const SizedBox(height: 8),
            ...pattern.sources.map((source) => _SourceTile(source: source)),
          ],
        ],
      ),
    );
  }
}

/// Small caption-style header used to introduce each detail section.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      spacing: 8,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.primary,
          ),
        ),
      ],
    );
  }
}

/// Renders a list of strings as bulleted rows with a configurable icon.
class _BulletList extends StatelessWidget {
  const _BulletList({
    required this.items,
    required this.bulletIcon,
    required this.bulletColor,
  });

  final List<String> items;
  final IconData bulletIcon;
  final Color bulletColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: items
          .map(
            (item) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(bulletIcon, size: 18, color: bulletColor),
                ),
                Expanded(
                  child: Text(
                    item,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          )
          .toList(),
    );
  }
}

/// Visually distinct card for safety-relevant contraindications.
class _ContraindicationsCard extends StatelessWidget {
  const _ContraindicationsCard({required this.contraindications});

  final List<String> contraindications;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errorColor = theme.colorScheme.error;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: errorColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: errorColor),
              Text(
                'Before you begin',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: errorColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _BulletList(
            items: contraindications,
            bulletIcon: Icons.remove,
            bulletColor: errorColor,
          ),
        ],
      ),
    );
  }
}

/// A single citation row. Author/publication are shown as secondary text;
/// the title stands in for a tappable link.
class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source});

  final Source source;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => launchUrl(Uri.parse(source.url)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              source.title,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.primary,
                decoration: TextDecoration.underline,
                decorationColor: theme.colorScheme.primary.withValues(
                  alpha: 0.4,
                ),
              ),
            ),
            Text(
              '${source.author} · ${source.publication}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Formats duration as a short pill, e.g. "~5 min".
class _RecommendedDurationRow extends StatelessWidget {
  const _RecommendedDurationRow({required this.duration});

  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final minutes = duration.inMinutes;
    final label = minutes >= 1 ? '~$minutes min' : '~${duration.inSeconds} sec';

    return Row(
      spacing: 6,
      children: [
        Icon(
          Icons.timer_outlined,
          size: 16,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        Text(
          '$label recommended',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
