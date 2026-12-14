import 'package:coairence/data/models/breathing_pattern.dart';
import 'package:coairence/data/repositories/breathe_repository.dart';
import 'package:coairence/ui/widgets/pattern_dock_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _hostSheet(BreathingPattern pattern) => MaterialApp(
  home: Scaffold(
    body: Align(
      alignment: Alignment.bottomCenter,
      child: PatternDockSheet(pattern: pattern, onStart: () {}),
    ),
  ),
);

void main() {
  testWidgets('expands to show details and collapses back', (tester) async {
    // Box Breathing has a mechanism section, so its details are non-empty.
    final pattern = BreatheRepository().patterns.first;

    await tester.pumpWidget(_hostSheet(pattern));
    await tester.pump();

    expect(find.text('Ready to breathe'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    // Collapsed: no details. The details list is lazy, so only content near
    // the top of the list is built once expanded — assert on that.
    expect(find.textContaining('Navy SEALs'), findsNothing);

    await tester.tap(find.text('Ready to breathe'));
    await tester.pump(); // flush the gesture arena
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Navy SEALs'), findsOneWidget);

    await tester.tap(find.text('Ready to breathe'));
    await tester.pump(); // flush the gesture arena
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Navy SEALs'), findsNothing);
    expect(find.text('Ready to breathe'), findsOneWidget);
  });

  testWidgets('pattern change collapses the sheet and swaps the header', (
    tester,
  ) async {
    final patterns = BreatheRepository().patterns;

    await tester.pumpWidget(_hostSheet(patterns[0]));
    await tester.pump();

    await tester.tap(find.text('Ready to breathe'));
    await tester.pump(); // flush the gesture arena
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Navy SEALs'), findsOneWidget);

    // Rebuilding with another pattern (as the grid selection does) must send
    // the sheet back down and swap the header to the new pattern.
    await tester.pumpWidget(_hostSheet(patterns[1]));
    await tester.pump(); // flush the gesture arena
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('Navy SEALs'), findsNothing);
    expect(find.text(patterns[1].name), findsOneWidget);
    expect(find.text(patterns[0].name), findsNothing);
  });
}
