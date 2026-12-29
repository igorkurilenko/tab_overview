import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tab_overview/tab_overview.dart';

import 'support.dart';

void main() {
  testWidgets('the grid foreground follows a pull and flight reversal', (
    tester,
  ) async {
    final screen = GlobalKey();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    const duration = Duration(milliseconds: 400);
    final controller = TabOverviewController<int>(
      initialTabs: [0],
      transition: const TabTransition(duration: duration, curve: Curves.linear),
    );
    addTearDown(controller.dispose);
    const bar = ValueKey('grid bar');
    const footer = ValueKey('grid footer');
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: screen,
          child: TabOverview<int>.builder(
            controller: controller,
            gridForegroundBuilder: (_) => Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Focus(
                    focusNode: focus,
                    child: Semantics(
                      label: 'Grid controls',
                      child: const ColoredBox(
                        key: bar,
                        color: Color(0xffff0000),
                        child: SizedBox(height: 100),
                      ),
                    ),
                  ),
                ),
                const Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: ColoredBox(
                    key: footer,
                    color: Color(0xffff0000),
                    child: SizedBox(height: 100),
                  ),
                ),
              ],
            ),
            topBarBuilder: (_, tab) {
              expect(tab, 0);
              return const SizedBox.shrink();
            },
            tabBuilder: (_, _) => const ColoredBox(color: Color(0xff0000ff)),
            tabThumbnailBuilder: (_, _) =>
                const ColoredBox(color: Color(0xff0000ff)),
            isTabRemovable: (_) => false,
            pullToCollapse: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final header = find.byKey(bar);
    final bottom = find.byKey(footer);
    final element = tester.element(header);
    final grid = find.byType(GridView);
    final shown = controller.pageShown;
    final samples = [shown.value];
    shown.addListener(() => samples.add(shown.value));
    Future<int> red({bool active = false}) async {
      expect(tester.element(header), same(element));
      expect(tester.getTopLeft(header), tester.getTopLeft(grid));
      expect(
        tester.getBottomRight(bottom),
        offsetMoreOrLessEquals(tester.getBottomRight(grid)),
      );
      expect(focus.canRequestFocus, active);
      expect(header.hitTestable(), active ? findsOneWidget : findsNothing);
      expect(bottom.hitTestable(), active ? findsOneWidget : findsNothing);
      expect(
        find.semantics.byLabel('Grid controls'),
        active ? findsOne : findsNothing,
      );
      final pixels = await ScreenPixels.capture(tester, screen);
      final top = pixels.at(100, 60).$1;
      expect(pixels.at(100, pixels.height - 60).$1, top);
      return top;
    }

    expect(await red(active: true), 255);
    controller.expand(0);
    await tester.pump();
    expect(await red(), 255); // The switcher's one-frame stand-in.
    expect(samples.last, 0);
    await tester.pumpAndSettle();
    expect(await red(), 0);
    expect(samples.last, 1);
    controller.setPageLift(50);
    await tester.pump();
    expect(await red(), 0); // Fully revealed grid, still a page.
    expect(shown.value, 1);
    controller.collapse();
    await tester.pump();
    expect(await red(), 0);
    await tester.pump();
    expect(await red(), 0);
    await tester.pump(duration ~/ 2);
    final halfway = await red();
    expect(halfway, inExclusiveRange(0, 255));
    expect(samples.last, closeTo(.5, .001));
    controller.expand(0);
    await tester.pump();
    expect(await red(), closeTo(halfway, 1));
    expect(shown.value, closeTo(.5, .001));
    await tester.pump();
    expect(await red(), closeTo(halfway, 1));
    await tester.pumpAndSettle();
    expect(await red(), 0);
    expect(samples.last, 1);
    controller.collapse(duration: Duration.zero);
    await tester.pumpAndSettle();
    expect(await red(active: true), 255);
    expect(samples.last, 0);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    controller.expand(0);
    await tester.pumpAndSettle();
    expect(await red(), 0);
    controller.collapse();
    await tester.pumpAndSettle();
    expect(await red(active: true), 255);
  });

  testWidgets('layoutBuilder wraps the grid inside its zoom and input gates', (
    tester,
  ) async {
    final controller = TabOverviewController<int>(
      initialTabs: List.generate(20, (i) => i),
    );
    final focus = FocusNode();
    addTearDown(focus.dispose);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TabOverview<int>.builder(
          controller: controller,
          tabBuilder: (_, tab) => Center(child: Text('T$tab')),
          layoutBuilder: (context, grid) => Scaffold(
            extendBody: true,
            body: grid,
            bottomNavigationBar: Align(
              heightFactor: 1,
              alignment: Alignment.bottomRight,
              child: TextButton(
                focusNode: focus,
                onPressed: () => taps++,
                child: const Text('New tab'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('New tab');
    final element = tester.element(button);
    final corner = tester.getBottomRight(find.byType(TextButton));
    final grid = find.byType(GridView);
    final gridElement = tester.element(grid);
    expect(
      find.descendant(of: find.byType(Scaffold), matching: grid),
      findsOneWidget,
    );
    final first = tester.getCenter(find.text('T0'));
    await tester.timedDrag(
      grid,
      const Offset(0, -120),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('T0')).dy, lessThan(first.dy));
    expect(tester.getBottomRight(find.byType(TextButton)), corner);

    void check({required bool active}) {
      expect(tester.element(button), same(element));
      expect(tester.element(grid), same(gridElement));
      expect(
        tester.getBottomRight(find.byType(TextButton)),
        offsetMoreOrLessEquals(tester.getBottomRight(grid)),
      );
      expect(focus.canRequestFocus, active);
      expect(button.hitTestable(), active ? findsOneWidget : findsNothing);
      expect(
        find.semantics.byLabel('New tab'),
        active ? findsOne : findsNothing,
      );
    }

    check(active: true);
    controller.expand(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final opening = tester.getBottomRight(grid).dx;
    check(active: false);
    await tester.pumpAndSettle();
    final expanded = tester.getBottomRight(grid).dx;
    expect(opening, inExclusiveRange(expanded, corner.dx));
    check(active: false);
    controller.setPageLift(25);
    await tester.pump();
    expect(
      tester.getBottomRight(grid).dx,
      closeTo((expanded + corner.dx) / 2, .01),
    );
    check(active: false);
    controller.collapse();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    check(active: false);
    await tester.pumpAndSettle();
    check(active: true);
    await tester.tap(button);
    expect(taps, 1);
  });

  testWidgets('disposes the grid\'s scroll controller', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TabOverview<int>.builder(
          controller: TabOverviewController<int>(initialTabs: [0, 1]),
          tabBuilder: (context, tab) => Center(child: Text('T$tab')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final grid = tester.widget<Scrollable>(find.byType(Scrollable)).controller!;

    await tester.pumpWidget(const SizedBox());

    expect(() => grid.addListener(() {}), throwsFlutterError);
  });

  testWidgets('moves thumbnails along the motion curve', (tester) async {
    const duration = Duration(milliseconds: 400);
    final controller = TabOverviewController<int>(initialTabs: [0, 1, 2]);
    await tester.pumpWidget(
      MaterialApp(
        home: TabOverview<int>.builder(
          controller: controller,
          tabBuilder: (context, tab) => Center(child: Text('T$tab')),
          // Holds each thumbnail in place until the end of its motion.
          thumbnailsMotion: const TabTransition(
            duration: duration,
            curve: Threshold(0.99),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final start = tester.getCenter(find.text('T1'));
    final end = tester.getCenter(find.text('T0'));

    controller.remove(0);
    final path = <Offset>[];
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(duration ~/ 25);
      path.add(tester.getCenter(find.text('T1')));
    }
    await tester.pumpAndSettle();

    expect(path, everyElement(start));
    expect(tester.getCenter(find.text('T1')), end);
  });

  // An anti-aliased path clip costs more than a square one, and only a
  // rounded or shaped decoration needs it.
  for (final (name, decoration, clip) in [
    ('square', const BoxDecoration(), Clip.hardEdge),
    (
      'rounded',
      BoxDecoration(borderRadius: BorderRadius.circular(16)),
      Clip.antiAlias,
    ),
    ('round', const BoxDecoration(shape: BoxShape.circle), Clip.antiAlias),
  ]) {
    testWidgets('clips a $name thumbnail with $clip', (tester) async {
      final controller = TabOverviewController<int>(initialTabs: [0, 1]);
      await tester.pumpWidget(
        MaterialApp(
          home: TabOverview<int>.builder(
            controller: controller,
            thumbnailDecoration: decoration,
            tabBuilder: (context, tab) => Center(child: Text('T$tab')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final clips = tester
          .widgetList<Container>(
            find.ancestor(
              of: find.text('T0'),
              matching: find.byType(Container),
            ),
          )
          .where((container) => container.decoration != null)
          .map((container) => container.clipBehavior);
      expect(clips, [clip]);
    });
  }
}
