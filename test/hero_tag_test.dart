import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hero_here/hero_here.dart';
import 'package:tab_overview/tab_overview.dart';

/// A tab whose hash code collides with every other's, as hash codes may.
class CollidingTab {
  CollidingTab(this.name);

  final String name;

  @override
  int get hashCode => 0;

  @override
  bool operator ==(Object other) => identical(this, other);
}

void main() {
  for (final delegate in [true, false]) {
    testWidgets(
      delegate
          ? 'an outer switcher flies a hero from a sibling into the page'
          : 'by default a page hero stays in the overview switcher',
      (tester) async {
        final controller = TabOverviewController<int>(
          initialTabs: [1],
          initialMode: TabOverviewMode.expanded,
        );
        const tag = 'document';

        Widget hero(String place) => HeroHere(
          key: ValueKey(place),
          tag: tag,
          flightShuttleBuilder: (_, _, _, _) => const Text('flying'),
          child: Text(place),
        );

        Widget app({required bool inPage}) => MaterialApp(
          home: HeroHereSwitcher(
            switchKey: inPage,
            child: Column(
              children: [
                Expanded(
                  child: TabOverview<int>.builder(
                    controller: controller,
                    flies: delegate ? (other) => other != tag : null,
                    tabThumbnailBuilder: (_, _) => const Text('thumbnail'),
                    tabBuilder: (_, _) =>
                        Center(child: inPage ? hero('page') : null),
                  ),
                ),
                SizedBox(
                  height: 80,
                  child: Center(child: inPage ? null : hero('sibling')),
                ),
              ],
            ),
          ),
        );

        await tester.pumpWidget(app(inPage: false));
        await tester.pumpAndSettle();
        final start = tester.getCenter(find.text('sibling'));
        await tester.pumpWidget(app(inPage: true));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        final shuttle = find.text('flying');
        if (delegate) {
          final end = tester.getCenter(find.byType(PageView));
          expect(
            tester.getCenter(shuttle).dy,
            inExclusiveRange(end.dy, start.dy),
          );
        } else {
          expect(shuttle, findsNothing);
        }
        await tester.pumpAndSettle();
        expect(shuttle, findsNothing);
        expect(find.text('page').hitTestable(), findsOneWidget);
      },
    );
  }

  testWidgets('shows and flies tabs whose hash codes collide', (tester) async {
    final a = CollidingTab('A');
    final b = CollidingTab('B');
    final controller = TabOverviewController<CollidingTab>(initialTabs: [a, b]);
    await tester.pumpWidget(
      MaterialApp(
        home: TabOverview<CollidingTab>.builder(
          controller: controller,
          tabBuilder: (context, tab) => Center(child: Text(tab.name)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A').hitTestable(), findsOneWidget);
    expect(find.text('B').hitTestable(), findsOneWidget);

    controller.expand(b);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(PageView), matching: find.text('B')),
      findsOneWidget,
    );

    controller.collapse();
    await tester.pumpAndSettle();
    expect(find.text('A').hitTestable(), findsOneWidget);
    expect(find.text('B').hitTestable(), findsOneWidget);
  });
}
