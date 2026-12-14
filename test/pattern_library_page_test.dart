import 'package:coairence/data/repositories/breathe_repository.dart';
import 'package:coairence/ui/viewmodels/home_page_provider.dart';
import 'package:coairence/ui/views/pattern_library_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shows the library and the docked start sheet', (tester) async {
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
    expect(find.text('Ready to breathe'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text(patterns.first.name), findsOneWidget);
  });

  testWidgets('card details button selects the pattern and unrolls the sheet', (
    tester,
  ) async {
    final patterns = BreatheRepository().patterns;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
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
    await tester.pump();
    await tester.pump();

    // The card's details button selects the pattern and expands the docked
    // sheet, which then shows the full details for that pattern.
    await tester.tap(find.byIcon(Icons.info_outline).at(1));
    await tester.pump(); // flush the gesture arena
    // The sheet runs its change animation (collapse, pop) and then unrolls
    // the new pattern's details.
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text(patterns[1].name), findsNWidgets(2));
    expect(find.textContaining('gentler alternative'), findsOneWidget);
    expect(find.text(patterns.first.name), findsNothing);
  });
}
