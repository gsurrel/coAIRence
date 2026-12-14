import 'package:coairence/ui/viewmodels/main_scaffold_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppTab', () {
    test('defines home, profile, and settings in order', () {
      expect(AppTab.values, hasLength(3));
      expect(AppTab.values, [AppTab.home, AppTab.profile, AppTab.settings]);
    });

    test('every tab has a non-empty label', () {
      for (final tab in AppTab.values) {
        expect(tab.label, isNotEmpty);
      }
    });
  });

  group('mainScaffoldTabProvider', () {
    test('defaults to home and reflects tab changes', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(mainScaffoldTabProvider), AppTab.home);

      container.read(mainScaffoldTabProvider.notifier).tab = AppTab.profile;
      expect(container.read(mainScaffoldTabProvider), AppTab.profile);
      expect(
        container.read(mainScaffoldTabProvider.notifier).tab,
        AppTab.profile,
      );
    });
  });
}
