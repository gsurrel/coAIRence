import 'dart:async';

import 'package:coairence/data/models/breath_step.dart';
import 'package:coairence/data/models/breathing_pattern.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:haptic_feedback/haptic_feedback.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User-facing configuration for breathing cues.
class BreathCueConfig {
  const BreathCueConfig({this.hapticsEnabled = true});

  final bool hapticsEnabled;
}

/// Haptic breathing-cue engine with page-level lifecycle.
///
/// The previous synthesized soundscape (flutter_soloud) was dropped: it caused
/// more integration problems than it solved and the soundscape itself was not
/// good. Cues are now purely haptic, which works with the app's visual guide.
///
/// Everything is driven by its own wall-clock timer (see [startCycle]), not by
/// the UI's per-frame animation ticks — Flutter's animation tickers stop
/// firing when the app isn't in the foreground, which would freeze the cues
/// mid-breath whenever the app was backgrounded. A plain [Timer.periodic]
/// keeps running independently of the renderer, and because each tick
/// recomputes cycle progress from real elapsed time (not a tick counter), a
/// throttled or delayed tick just catches back up instead of drifting.
class BreathCueService {
  BreathCueConfig _config = const BreathCueConfig();
  bool _settingsLoaded = false;

  /// Exposes current config for reading by settings UI.
  BreathCueConfig get currentConfig => _config;

  // --- Active-cycle clock state ---
  Timer? _clockTimer;
  BreathingPattern? _activePattern;
  Duration _activeCycleDuration = Duration.zero;
  Duration _activeTotalDuration = Duration.zero;
  double _activeSpeedMultiplier = 1;
  DateTime? _cycleStartedAt;

  BreathPhase _lastPhase = BreathPhase.idle;
  BreathMode _lastMode = BreathMode.nose;

  static const Duration _tickInterval = Duration(milliseconds: 40); // ~25Hz

  Future<void> _ensureSettingsLoaded() async {
    if (_settingsLoaded) return;
    _settingsLoaded = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      _config = BreathCueConfig(
        hapticsEnabled: prefs.getBool('haptics_enabled') ?? true,
      );
    }
    // Catch and log all errors happening.
    // ignore: avoid_catches_without_on_clauses
    catch (e) {
      debugPrint('[BreathCue] failed to load settings: $e');
    }
  }

  /// Persists [config] and applies it to any running cycle immediately.
  Future<void> updateConfig(BreathCueConfig config) async {
    _config = config;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('haptics_enabled', config.hapticsEnabled);
  }

  /// Begins driving the haptic cues for one full exercise —
  /// [totalRepetitions] cycles of [pattern], sped up by [speedMultiplier].
  ///
  /// Runs on its own [Timer.periodic], independent of the widget tree, so it
  /// keeps going smoothly even if the app is backgrounded and Flutter's
  /// animation frames stop. Call [stop] to end it early (e.g. the user
  /// leaves the page); it also stops itself once [totalRepetitions] have
  /// elapsed in real time.
  Future<void> startCycle({
    required BreathingPattern pattern,
    required int totalRepetitions,
    double speedMultiplier = 1,
  }) async {
    await _ensureSettingsLoaded();

    final safeSpeed = speedMultiplier > 0 ? speedMultiplier : 1.0;

    _activePattern = pattern;
    _activeCycleDuration = pattern.totalDuration;
    _activeTotalDuration = Duration(
      microseconds:
          (pattern.totalDuration.inMicroseconds * totalRepetitions / safeSpeed)
              .round(),
    );
    _activeSpeedMultiplier = safeSpeed;
    _cycleStartedAt = DateTime.now();
    _lastPhase = BreathPhase.idle;
    _lastMode = BreathMode.nose;

    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(_tickInterval, _onClockTick);
  }

  void _onClockTick(Timer timer) {
    final pattern = _activePattern;
    final startedAt = _cycleStartedAt;
    if (pattern == null || startedAt == null) {
      timer.cancel();
      return;
    }

    final elapsed = DateTime.now().difference(startedAt);
    if (elapsed >= _activeTotalDuration) {
      timer.cancel();
      unawaited(stop());
      return;
    }

    final cycleMs = _activeCycleDuration.inMilliseconds;
    if (cycleMs == 0) return;

    final scaledElapsedMs = elapsed.inMilliseconds * _activeSpeedMultiplier;
    final progress = (scaledElapsedMs % cycleMs) / cycleMs;

    final phase = pattern.getBreathPhase(progress);
    final mode = pattern.getBreathMode(progress);

    if (mode != _lastMode) {
      // Tactile "flag" the instant the guidance switches nostril (or to/from
      // mouth breathing), so it's followable without looking.
      unawaited(_triggerModeChangeHaptic());
    }

    if (phase != _lastPhase && phase != BreathPhase.idle) {
      unawaited(triggerHaptic(phase));
    }

    _lastPhase = phase;
    _lastMode = mode;
  }

  /// Stops the cue clock for the current exercise.
  /// Safe to call multiple times.
  Future<void> stop() async {
    _clockTimer?.cancel();
    _clockTimer = null;
    _cycleStartedAt = null;
    _activePattern = null;
    _lastPhase = BreathPhase.idle;
    _lastMode = BreathMode.nose;
  }

  /// Cancels the clock. Only call when truly destroying the service.
  void dispose() {
    _clockTimer?.cancel();
    _clockTimer = null;
  }

  Future<void> triggerHaptic(BreathPhase phase) async {
    if (!_config.hapticsEnabled) return;

    final canVibrate = await Haptics.canVibrate();
    if (!canVibrate) return;

    final type = switch (phase) {
      BreathPhase.inhale => HapticsType.light,
      BreathPhase.exhale => HapticsType.soft,
      BreathPhase.holdIn => HapticsType.heavy,
      BreathPhase.holdOut => HapticsType.selection,
      BreathPhase.idle => null,
    };

    if (type != null) {
      await Haptics.vibrate(type);
    }
  }

  Future<void> _triggerModeChangeHaptic() async {
    if (!_config.hapticsEnabled) return;

    final canVibrate = await Haptics.canVibrate();
    if (!canVibrate) return;

    await Haptics.vibrate(HapticsType.selection);
  }
}

final breathCueServiceProvider = Provider<BreathCueService>((ref) {
  final service = BreathCueService();
  ref.onDispose(service.dispose);
  return service;
});
