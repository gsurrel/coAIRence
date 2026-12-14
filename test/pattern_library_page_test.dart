import 'package:coairence/data/repositories/breathe_repository.dart';
import 'package:coairence/ui/viewmodels/home_page_provider.dart';
import 'package:coairence/ui/views/pattern_library_page.dart';
import 'package:coairence/ui/widgets/pattern_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shows the library and updates the start bar on selection', (
    tester,
  ) async {
    final patterns = BreatheRepository().patterns;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // Keep breathPageProvider away from the real profile database.
          homePageProvider.overrideWith(
            (ref) async => const HomePageState(
              lastPattern: null,
              mostUsedPattern: null,
              suggestedPattern: null,
            ),
          ),
        ],
        child: const MaterialApp(home: PatternLibraryPage()),
      ),
    );
    // Let the overridden provider resolve and rebuild the page.
    await tester.pump();
    await tester.pump();

    expect(find.text('Choose a pattern'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text(patterns.first.name), findsOneWidget);

    // Select the second card; the start bar follows the selection.
    await tester.tap(find.byType(PatternCard).at(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(patterns[1].name), findsOneWidget);
    expect(find.text(patterns.first.name), findsNothing);
  });
}
