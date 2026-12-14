import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the Android task alive when the user presses Back at the root.
/// Prevents the app beeing stuck on a black screen when
/// quitting pressing Back and coming back to the app.
class AndroidBackToBackground extends StatelessWidget {
  const AndroidBackToBackground({required this.child, super.key});

  final Widget child;

  static const MethodChannel _channel = MethodChannel(
    'org.surrel.coairence/lifecycle',
  );

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) return child;

    return PopScope(
      // The root route must not pop. When a library or exercise route is on
      // top, this PopScope is no longer the current route's scope, so normal
      // back navigation still pops those pages.
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_moveTaskToBack());
      },
      child: child,
    );
  }

  Future<void> _moveTaskToBack() async {
    try {
      await _channel.invokeMethod<void>('moveTaskToBack');
    } on MissingPluginException catch (e) {
      debugPrint('[AndroidBackToBackground] channel unavailable: $e');
    } on PlatformException catch (e) {
      debugPrint('[AndroidBackToBackground] moveTaskToBack failed: $e');
    }
  }
}
