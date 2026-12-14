import 'package:coairence/ui/widgets/shader_backdrop.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen shader backdrop for pushed routes (pattern library, exercise).
class ShaderRouteBackdrop extends StatelessWidget {
  const ShaderRouteBackdrop({super.key});

  /// Zoom factor at the start of the transition.
  static const double _entryZoom = 1.4;

  @override
  Widget build(BuildContext context) {
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null) return const SizedBox.expand();

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => ShaderBackdrop(
        animationValue: animation.value,
        isAnimating:
            animation.status == AnimationStatus.forward ||
            animation.status == AnimationStatus.reverse,
        zoom: _entryZoom + (1 - _entryZoom) * animation.value,
      ),
    );
  }
}
