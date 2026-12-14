import 'package:material_ui/material_ui.dart';

/// Push transition that zooms the incoming page in.
///
/// Pushed routes (pattern library, exercise) are not tab changes, so instead
/// of the horizontal tab slide they share the backdrop's zoom language: the
/// page scales up from slightly smaller while fading in, and the reverse
/// plays on pop.
class ZoomPageRoute<T> extends PageRouteBuilder<T> {
  ZoomPageRoute({required WidgetBuilder builder, super.settings})
    : super(
        transitionDuration: const Duration(milliseconds: 350),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );

          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
              child: child,
            ),
          );
        },
      );
}

/// Pushes [builder] with a [ZoomPageRoute].
Future<T?> pushZoom<T>(BuildContext context, WidgetBuilder builder) =>
    Navigator.of(context).push(ZoomPageRoute<T>(builder: builder));
