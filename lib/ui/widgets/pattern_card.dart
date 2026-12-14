import 'package:coairence/data/models/breathing_pattern.dart';
import 'package:coairence/ui/widgets/breath_guide.dart';
import 'package:coairence/ui/widgets/pattern_tag_icon.dart';
import 'package:material_ui/material_ui.dart';

/// A selectable card previewing a [BreathingPattern]: name, live preview
/// animation, difficulty, cycle duration, and tags.
class PatternCard extends StatelessWidget {
  const PatternCard({
    required this.pattern,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final BreathingPattern pattern;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Derive colors directly from the theme for Light/Dark mode compatibility
    final borderColor = isSelected
        ? theme.colorScheme.primary
        : theme.colorScheme.outlineVariant;

    final cardColor = isSelected
        ? theme.colorScheme.surface.withValues(alpha: 0.2)
        : theme.colorScheme.surface.withValues(alpha: 0.6);

    return Card(
      elevation: isSelected ? 4 : 1,
      color: cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: isSelected ? 2 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Icon(pattern.icon, color: pattern.accentColor, size: 24),
              Expanded(
                child: Center(
                  child: BreathGuide(
                    pattern: pattern,
                    totalRepetitions: 1,
                    isPreview: true,
                    onExerciseCompleted: () {},
                  ),
                ),
              ),
              _CardFooter(pattern: pattern),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardFooter extends StatelessWidget {
  const _CardFooter({required this.pattern});

  final BreathingPattern pattern;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(
          _formatDuration(pattern.totalDuration),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 4,
          children: pattern.tags.map((tag) {
            return PatternTagIcon(tag);
          }).toList(),
        ),
      ],
    );
  }

  String _formatDuration(Duration d) {
    if (d.inSeconds < 60) return '${d.inSeconds}s cycle';
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '${m}m ${s}s cycle';
  }
}
