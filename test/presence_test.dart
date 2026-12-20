import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tab_overview/tab_overview.dart';

import 'support.dart';

late StateSetter rebuildParent;

Future<TabOverviewController<int>> pumpOverview(
  WidgetTester tester, {
  double removalScale = 0,
}) async {
  final controller = TabOverviewController<int>(initialTabs: [0, 1, 2, 3]);
  await tester.pumpWidget(
    MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) {
          rebuildParent = setState;
          return TabOverview<int>.builder(
            controller: controller,
            removalScale: removalScale,
            tabBuilder: (context, tab) => Center(child: Text('T$tab')),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

double scaleOf(WidgetTester tester, int tab) => tester
    .widget<ScaleTransition>(
      find
          .ancestor(
            of: find.text('T$tab'),
            matching: find.byType(ScaleTransition),
          )
          .first,
    )
    .scale
    .value;

void main() {
  testWidgets('the thumbnail and its button shrink less but fade all the way', (
    tester,
  ) async {
    final controller = TabOverviewController<int>(initialTabs: [0]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: TabOverview<int>.builder(
          controller: controller,
          removalScale: .8,
          tabThumbnailBuilder: (_, tab) => Text('Thumb $tab'),
          tabBuilder: (_, tab) => Text('Page $tab'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final thumb = find.text('Thumb 0');
    final button = find.byType(RemoveTabButton);
    final original = tester.element(thumb);
    final bounds = tester.getRect(thumb);

    controller.remove(0, curve: Curves.easeIn);
    await tester.pump();
    for (var step = 1; step <= 4; step++) {
      await tester.pump(const Duration(milliseconds: 70));
      expect(tester.element(thumb), same(original));
      final opacity = Curves.easeIn.transform(1 - step / 5);
      for (final child in [thumb, button]) {
        final fade = find.ancestor(
          of: child,
          matching: find.byType(FadeTransition),
        );
        final scale = find.ancestor(
          of: child,
          matching: find.byType(ScaleTransition),
        );
        expect(
          tester.widget<FadeTransition>(fade.first).opacity.value,
          closeTo(opacity, .001),
        );
        expect(
          tester.widget<ScaleTransition>(scale.first).scale.value,
          closeTo(.8 + .2 * opacity, .001),
        );
      }
      expect((tester.getCenter(thumb) - bounds.center).distance, lessThan(.01));
    }
    await tester.pumpAndSettle();
    expect(thumb, findsNothing);
    expect(button, findsNothing);
  });

  for (final curve in [Curves.linear, Curves.easeIn]) {
    testWidgets(
      'removal starts at the size reached while adding along $curve',
      (tester) async {
        final controller = await pumpOverview(tester, removalScale: .8);
        controller.add(4, curve: curve);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 140));
        final start = curve.transform(.4);
        expect(scaleOf(tester, 4), closeTo(start, .001));
        controller.remove(4);
        await tester.pump();
        expect(scaleOf(tester, 4), closeTo(start, .001));
        rebuildParent(() {});
        await tester.pump(const Duration(milliseconds: 70));
        expect(scaleOf(tester, 4), closeTo(start * .9, .001));
        final fade = find.ancestor(
          of: find.text('T4'),
          matching: find.byType(FadeTransition),
        );
        expect(
          tester.widget<FadeTransition>(fade.first).opacity.value,
          closeTo(start / 2, .001),
        );
        await tester.pumpAndSettle();
        expect(find.text('T4'), findsNothing);
      },
    );
  }

  for (final frames in [5, 15]) {
    testWidgets('a tab added again $frames frames into its removal shows', (
      tester,
    ) async {
      final controller = await pumpOverview(tester);

      controller.remove(2);
      await pumpFrames(tester, frames);
      controller.add(2);
      await tester.pumpAndSettle();

      expect(controller.tabs, [0, 1, 3, 2]);
      expect(find.text('T2'), findsOneWidget);
      expect(find.text('T2').hitTestable(), findsOneWidget);
      expect(scaleOf(tester, 2), 1);
    });
  }

  testWidgets('a tab removed and another added in the same event both show '
      'as they should', (tester) async {
    final controller = await pumpOverview(tester);

    controller.remove(1);
    controller.add(9);
    await tester.pumpAndSettle();

    expect(controller.tabs, [0, 2, 3, 9]);
    expect(find.text('T1'), findsNothing);
    for (final tab in controller.tabs) {
      expect(find.text('T$tab').hitTestable(), findsOneWidget);
    }
  });

  testWidgets('a tab added again in the same event as its removal shows', (
    tester,
  ) async {
    final controller = await pumpOverview(tester);

    controller.remove(1);
    controller.add(1);
    await tester.pumpAndSettle();

    expect(controller.tabs, [0, 2, 3, 1]);
    expect(find.text('T1').hitTestable(), findsOneWidget);
    expect(scaleOf(tester, 1), 1);
  });

  testWidgets('an added tab grows in while the parent rebuilds', (
    tester,
  ) async {
    final controller = await pumpOverview(tester);

    controller.add(4);
    final scales = <double>[];
    for (var frame = 0; frame < 25; frame++) {
      rebuildParent(() {});
      await tester.pump(const Duration(milliseconds: 16));
      scales.add(scaleOf(tester, 4));
    }

    expect(scales.first, lessThan(0.1));
    expect(scales.last, 1);
    for (var frame = 1; frame < scales.length; frame++) {
      expect(scales[frame], greaterThanOrEqualTo(scales[frame - 1]));
    }
    expect(
      scales.where((scale) => scale > 0 && scale < 1).length,
      greaterThan(15),
    );
  });

  // Its add animation hands over to its remove animation, which the
  // remove builder gives it.
  for (final (added, removed) in [
    ([4], 4),
    ([4, 5], 4),
  ]) {
    testWidgets('tab $removed removed while it grows in, after adding '
        '$added, shrinks away', (tester) async {
      final controller = await pumpOverview(tester);
      added.forEach(controller.add);
      await pumpFrames(tester, 5);
      expect(scaleOf(tester, removed), inExclusiveRange(0, 1));

      controller.remove(removed);
      final scales = <double>[];
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.text('T$removed').evaluate().isEmpty) break;
        scales.add(scaleOf(tester, removed));
      }
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (var frame = 1; frame < scales.length; frame++) {
        expect(scales[frame], lessThanOrEqualTo(scales[frame - 1]));
      }
      expect(find.text('T$removed'), findsNothing);
      expect(controller.tabs, [
        0,
        1,
        2,
        3,
        ...added.where((t) => t != removed),
      ]);
    });
  }
}
