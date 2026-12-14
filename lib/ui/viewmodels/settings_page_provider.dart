import 'package:coairence/data/repositories/safe_execution.dart';
import 'package:coairence/data/services/breath_cue_service.dart';
import 'package:coairence/data/services/error_logger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// State for app settings.
class SettingsState {
  const SettingsState({this.hapticsEnabled = true});

  final bool hapticsEnabled;

  SettingsState copyWith({bool? hapticsEnabled}) => SettingsState(
    hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
  );
}

final settingsProvider = AsyncNotifierProvider<SettingsNotifier, SettingsState>(
  SettingsNotifier.new,
);

/// All errors logged so far, from this run and any previous run (persisted
/// via [ErrorLogger]), newest last.
///
/// Also stays live: subscribes to [ErrorLogger.errorStream] and invalidates
/// itself on every new entry, so an error that happens while this page is
/// open shows up without the user having to leave and come back.
final errorLogsProvider = FutureProvider<List<Map<String, String>>>((
  ref,
) async {
  final subscription = ErrorLogger.errorStream.listen((_) {
    ref.invalidateSelf();
  });
  ref.onDispose(subscription.cancel);

  return ErrorLogger.getLogs();
});

class SettingsNotifier extends AsyncNotifier<SettingsState> {
  @override
  Future<SettingsState> build() async {
    final prefs = await SharedPreferences.getInstance();
    return SettingsState(
      hapticsEnabled: prefs.getBool('haptics_enabled') ?? true,
    );
  }

  Future<void> setHapticsEnabled({required bool enabled}) async {
    // Optimistic UI update
    state = AsyncData(SettingsState(hapticsEnabled: enabled));

    final cueService = ref.read(breathCueServiceProvider);
    await SafeExecution.safe(
      () => cueService.updateConfig(BreathCueConfig(hapticsEnabled: enabled)),
    );
  }
}
