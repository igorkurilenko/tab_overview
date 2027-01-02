import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tab_overview/tab_overview.dart';

final pages = find.byType(PageView);
final bar = find.byKey(const Key('bar'));

TabOverviewController<int> expanded(List<int> tabs, {int? active}) =>
    TabOverviewController<int>(
      initialTabs: tabs,
      activeTab: active,
      initialMode: TabOverviewMode.expanded,
    );

Widget app(
  TabOverviewController<int> controller, {
  VoidCallback? onTrailingSwipe,
  bool allowPageSwipes = true,
  ScrollBehavior? scrollBehavior,
  TextDirection direction = TextDirection.ltr,
  bool showBar = true,
  bool showOverview = true,
}) => MaterialApp(
  home: Material(
    child: Column(
      children: [
        Expanded(
          child: Directionality(
            textDirection: direction,
            child: showOverview
                ? TabOverview<int>.builder(
                    controller: controller,
                    pullToCollapse: true,
                    allowPageSwipes: allowPageSwipes,
                    scrollBehavior: scrollBehavior,
                    onTrailingSwipe: onTrailingSwipe,
                    trailingPageBuilder: (_) => const Center(child: Text('+')),
                    tabBuilder: (_, tab) => Center(child: Text('T$tab')),
                  )
                : const SizedBox(),
          ),
        ),
        if (showBar)
          TabPageDragSurface<int>(
            key: const Key('bar'),
            controller: controller,
            child: SizedBox(
              height: 60,
              width: double.infinity,
              child: ValueListenableBuilder<TabPageProgress<int>?>(
                valueListenable: controller.pageProgress,
                builder: (_, progress, _) =>
                    Text('Editor ${progress?.settledTab}'),
              ),
            ),
          ),
      ],
    ),
  ),
);

// Pick up, move horizontally, and hold. No fling on release.
Future<TestGesture> drag(WidgetTester tester, Finder from, double dx) async {
  final gesture = await tester.startGesture(tester.getCenter(from));
  await gesture.moveBy(Offset(30 * dx.sign, 0));
  await tester.pump();
  await gesture.moveBy(Offset(dx, 0));
  await tester.pump();
  return gesture;
}

const coastFrame = Duration(milliseconds: 16);

// One sample per frame from release to the actual stop, in logical pixels.
Future<List<double>> coast(WidgetTester tester) async {
  final position = tester.widget<PageView>(pages).controller!.position;
  final samples = [position.pixels];
  await tester.pump();
  while (position.isScrollingNotifier.value) {
    await tester.pump(coastFrame);
    samples.add(position.pixels);
    expect(samples.length, lessThan(90), reason: 'The pager must come to rest');
  }
  return samples;
}

List<int> recordLandings(TabOverviewController<int> controller) {
  final landings = <int>[];
  controller.pageProgress.addListener(() {
    final progress = controller.pageProgress.value;
    if (progress != null && !progress.isScrolling) {
      landings.add(progress.settledIndex);
    }
  });
  return landings;
}

void expectSoftLanding(List<double> samples, double target) {
  final direction = (target - samples.first).sign;
  expect(samples.length, greaterThan(8));
  var previousStep = double.infinity;
  for (var i = 1; i < samples.length; i++) {
    final step = (samples[i] - samples[i - 1]) * direction;
    expect(step, greaterThanOrEqualTo(0));
    expect((target - samples[i]) * direction, greaterThanOrEqualTo(0));
    // After launch, even a long glide keeps slowing into the boundary.
    if (i > 8) expect(step, lessThanOrEqualTo(previousStep + .02));
    previousStep = step;
  }
  expect(samples.indexOf(target), samples.length - 1);
  expect(samples.last, target);
  expect(previousStep, lessThan(.1));
}

void main() {
  testWidgets('an interrupted glide still snaps the linked editor to a page', (
    tester,
  ) async {
    final controller = expanded([0, 1, 2]);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    await tester.fling(bar, const Offset(-250, 0), 1200);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));
    final pager = tester.widget<PageView>(pages).controller!;
    final interrupted = pager.page!;
    expect(interrupted, isNot(interrupted.roundToDouble()));
    (pager.position as ScrollPositionWithSingleContext).goIdle();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(pager.page, interrupted.roundToDouble());
    expect(controller.pageProgress.value!.isScrolling, isFalse);
    expect(controller.pageProgress.value!.settledTab, interrupted.round());
  });
  for (final direction in TextDirection.values) {
    testWidgets('two short flicks before halfway build speed in $direction', (
      tester,
    ) async {
      final controller = expanded([0, 1, 2, 3, 4]);
      await tester.pumpWidget(
        app(controller, allowPageSwipes: false, direction: direction),
      );
      final progress = controller.pageProgress;
      final landings = recordLandings(controller);
      final flick = Offset(direction == TextDirection.ltr ? -100 : 100, 0);
      await tester.fling(bar, flick, 1200);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      final caught = progress.value!.page;
      expect(caught, inExclusiveRange(.1, .4));
      await tester.fling(bar, flick, 1200);
      final released = progress.value!.page;
      expect(released, inExclusiveRange(caught, .5));
      expect(progress.value!.settledTab, 0);
      final quick = await coast(tester);
      expect(landings, [2]);
      expect(controller.activeTab, 2);

      // Same position and final flick, but let the held momentum expire.
      controller.activeTab = 0;
      landings.clear();
      await tester.fling(bar, flick, 1200);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      await tester.fling(
        bar,
        flick,
        1200,
        initialOffset: flick / 100,
        initialOffsetDelay: const Duration(milliseconds: 500),
      );
      expect(progress.value!.page, closeTo(released, .005));
      final held = await coast(tester);
      expect(landings, [1]);
      expect(quick[1] - quick.first, greaterThan(1.5 * (held[1] - held.first)));
    });
  }

  testWidgets('linked fling speed selects a page and eases to its center', (
    tester,
  ) async {
    final controller = expanded([0, 1, 2, 3, 4]);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    final pager = tester.widget<PageView>(pages).controller!;
    final position = pager.position;
    final extent = position.viewportDimension * pager.viewportFraction;
    expect(pager.viewportFraction, greaterThan(1));
    await tester.fling(bar, const Offset(-170, 0), 1200);
    final gentle = await coast(tester);
    expectSoftLanding(gentle, position.minScrollExtent + extent);
    expect(controller.pageProgress.value!.page, 1);
    controller.activeTab = 0;
    await tester.fling(bar, const Offset(-170, 0), 7000);
    final fast = await coast(tester);
    final landing = controller.pageProgress.value!.page;
    expect(landing, inExclusiveRange(1, 4));
    expect(fast[1] - fast.first, greaterThan(gentle[1] - gentle.first));
    expectSoftLanding(fast, position.minScrollExtent + landing * extent);
  });

  for (final (width, distance, destination) in [
    (390.0, 100.0, 5),
    (1180.0, 480.0, 6),
  ]) {
    testWidgets(
      'single and triple flicks restore the editor promptly at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 700);
        addTearDown(tester.view.reset);
        final controller = expanded([0, 1, 2, 3, 4, 5, 6, 7]);
        await tester.pumpWidget(app(controller, allowPageSwipes: false));
        final pager = tester.widget<PageView>(pages).controller!;
        final position = pager.position;
        final extent = position.viewportDimension * pager.viewportFraction;
        final speed = distance * 10; // 100 ms per flick.
        Future<void> flick() => tester.fling(bar, Offset(-distance, 0), speed);

        await flick();
        final single = await coast(tester);
        expectSoftLanding(single, position.minScrollExtent + extent);
        expect(
          (coastFrame * (single.length - 1)).inMilliseconds,
          inInclusiveRange(400, 500),
        );

        controller.activeTab = 0;
        final landings = recordLandings(controller);
        await flick();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 90));
        await flick();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 88));
        final beforeCatch = position.pixels;
        await tester.pump(const Duration(milliseconds: 2));
        final caughtSpeed = (position.pixels - beforeCatch) / .002;
        await flick();
        final triple = await coast(tester);
        final target = position.minScrollExtent + destination * extent;
        expect((target - triple.first) / extent, inInclusiveRange(3, 5));
        final expectedLaunch =
            (speed + caughtSpeed) * coastFrame.inMilliseconds / 1000;
        expect(
          triple[1] - triple.first,
          closeTo(expectedLaunch, expectedLaunch * .2),
        );
        expectSoftLanding(triple, target);
        expect(
          (coastFrame * (triple.length - 1)).inMilliseconds,
          inInclusiveRange(550, 750),
        );
        // The last few pixels shouldn't hold the editor for a quarter second.
        final tailFrames = triple.where((offset) => target - offset < 3).length;
        expect((coastFrame * tailFrames).inMilliseconds, lessThan(200));
        expect(landings, [destination]);
        expect(controller.pageProgress.value!.isScrolling, isFalse);
        await tester.pump();
        expect(find.text('Editor $destination'), findsOneWidget);
      },
    );
  }

  for (final forward in [true, false]) {
    testWidgets(
      'a fast linked swipe brakes at the ${forward ? 'last' : 'first'} '
      'page even on bouncing platforms',
      (tester) async {
        final controller = expanded([0, 1, 2], active: 1);
        await tester.pumpWidget(
          app(
            controller,
            allowPageSwipes: false,
            scrollBehavior: const MaterialScrollBehavior().copyWith(
              physics: const BouncingScrollPhysics(),
            ),
          ),
        );
        final position = tester.widget<PageView>(pages).controller!.position;
        final edge = forward
            ? position.maxScrollExtent
            : position.minScrollExtent;
        final sign = forward ? -1.0 : 1.0;
        await tester.fling(bar, Offset(sign * 690, 0), 7500);
        final samples = await coast(tester);
        expectSoftLanding(samples, edge);
        expect(controller.pageProgress.value!.page, forward ? 2 : 0);
        await tester.fling(bar, Offset(sign * 200, 0), 6000);
        expect((edge - position.pixels) * sign, inExclusiveRange(0, 200));
        expect(controller.pageProgress.value!.trailingProgress, 0);
        expectSoftLanding(await coast(tester), edge);
        expect(controller.pageProgress.value!.page, forward ? 2 : 0);
      },
    );
  }

  for (final direction in TextDirection.values) {
    testWidgets(
      'linked edges resist, reverse immediately and return in $direction',
      (tester) async {
        final controller = expanded([0, 1, 2]);
        await tester.pumpWidget(
          app(controller, allowPageSwipes: false, direction: direction),
        );
        final pager = tester.widget<PageView>(pages).controller!;
        final position = pager.position;
        final width = position.viewportDimension;
        final stride = width * pager.viewportFraction;
        for (final index in [0, 2]) {
          controller.activeTab = index;
          final edge = index == 0
              ? position.minScrollExtent
              : position.maxScrollExtent;
          final sign = index == 0 ? -1.0 : 1.0;
          final dx = direction == TextDirection.ltr ? -sign : sign;
          double stretch() => (position.pixels - edge) * sign;
          final landings = recordLandings(controller);
          final touch = await drag(tester, bar, dx * 100);
          final start = stretch();
          expect(start, inExclusiveRange(0, 100));
          await touch.moveBy(Offset(dx * 100, 0));
          expect(stretch() - start, inExclusiveRange(0, start));
          await touch.moveBy(Offset(dx * width * 4, 0));
          final limit = stretch();
          expect(limit, inInclusiveRange(width * .24, width * .25));
          final progress = controller.pageProgress;
          expect(
            progress.value!.page,
            closeTo(index + sign * limit / stride, .0001),
          );
          expect(
            progress.value!.edgeDisplacement,
            closeTo(sign * limit / width, .0001),
          );
          expect(progress.value!.trailingProgress, 0);
          expect(controller.activeIndex, index);
          await touch.moveBy(Offset(-dx * 12, 0));
          expect(stretch(), closeTo(limit - 12, .001));
          await touch.up();
          expectSoftLanding(await coast(tester), edge);
          expect(landings, [index]);
          expect(progress.value!.page, index);
          expect(progress.value!.edgeDisplacement, 0);
        }
      },
    );
  }

  testWidgets('a single linked tab stretches either way and cancels in place', (
    tester,
  ) async {
    final controller = expanded([7]);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    final progress = controller.pageProgress;
    final landings = recordLandings(controller);
    final touch = await drag(tester, bar, 180);
    expect(progress.value!.page, lessThan(0));
    await touch.moveBy(const Offset(-300, 0));
    final stretched = progress.value!.page;
    expect(stretched, greaterThan(0));
    expect(progress.value!.trailingProgress, 0);
    await touch.cancel();
    expect(progress.value!.page, stretched);
    await tester.pumpAndSettle();
    expect(progress.value!.page, 0);
    expect(progress.value!.isCanceled, isTrue);
    expect(landings, [0]);
    expect(controller.activeTab, 7);
  });

  testWidgets('a caught edge return does not boost an inward flick', (
    tester,
  ) async {
    final controller = expanded([0, 1, 2, 3]);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    final landings = recordLandings(controller);
    await tester.fling(bar, const Offset(600, 0), 6000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.pageProgress.value!.page, lessThan(0));
    await tester.fling(bar, const Offset(-210, 0), 1600);
    expect(controller.pageProgress.value!.page, greaterThan(0));
    final samples = await coast(tester);
    expect(samples[1] - samples.first, lessThan(65));
    expect(landings, [1]);
  });

  testWidgets('linked edge displacement follows the viewport across resize', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 700);
    addTearDown(tester.view.reset);
    final controller = expanded([0, 1]);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    final progress = controller.pageProgress;
    final position = tester.widget<PageView>(pages).controller!.position;
    final touch = await drag(tester, bar, 120);
    final stretch = progress.value!.edgeDisplacement;
    expect(stretch, inExclusiveRange(-.25, 0));
    tester.view.physicalSize = const Size(800, 700);
    await tester.pump();
    expect(progress.value!.edgeDisplacement, stretch);
    expect(
      position.pixels - position.minScrollExtent,
      closeTo(800 * stretch, .001),
    );
    await touch.moveBy(const Offset(-240, 0));
    expect(progress.value!.page, inExclusiveRange(0, 1));
    expect(progress.value!.edgeDisplacement, 0);
    await touch.moveBy(const Offset(-980, 0));
    expect(progress.value!.settledIndex, 0);
    expect(progress.value!.edgeDisplacement, greaterThan(0));
    await touch.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(position.outOfRange, isTrue);
    expect(
      progress.value!.edgeDisplacement,
      closeTo((position.pixels - position.maxScrollExtent) / 800, .0001),
    );
    await tester.pumpAndSettle();
    expect(progress.value!.edgeDisplacement, 0);
    expect(progress.value!.settledIndex, 1);
  });

  testWidgets('a reverse flick brakes a fast linked glide without a boost', (
    tester,
  ) async {
    final controller = expanded([0, 1, 2, 3, 4, 5], active: 2);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    await tester.fling(bar, const Offset(-160, 0), 7000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final progress = controller.pageProgress;
    expect(progress.value!.page, inExclusiveRange(2.4, 3));
    await tester.fling(bar, const Offset(100, 0), 1200);
    final samples = await coast(tester);
    expect(samples[1], lessThan(samples.first));
    expect(progress.value!.page, 2);
    expect(progress.value!.isCanceled, isFalse);
  });

  testWidgets('a linked flick cannot inherit speed from a canceled return', (
    tester,
  ) async {
    final controller = expanded([0, 1, 2, 3], active: 1);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    final landings = recordLandings(controller);
    final touch = await drag(tester, bar, -600);
    await touch.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final progress = controller.pageProgress;
    expect(progress.value!.isCanceled, isTrue);
    expect(progress.value!.page, inExclusiveRange(1.2, 1.6));
    await tester.fling(bar, const Offset(100, 0), 1200);
    final samples = await coast(tester);
    expect(samples.first - samples[1], inExclusiveRange(0, 40));
    expect(landings, [1]);
    expect(progress.value!.isCanceled, isFalse);
  });

  testWidgets('resizing during a linked glide keeps the intended tab', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 600);
    addTearDown(tester.view.reset);
    final controller = expanded([0, 1, 2, 3, 4, 5]);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    final landings = recordLandings(controller);
    await tester.fling(bar, const Offset(-160, 0), 7000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    tester.view.physicalSize = const Size(360, 600);
    await tester.pumpAndSettle();
    expect(landings, [2]);
    expect(controller.pageProgress.value!.page, 2);
  });

  testWidgets('an idle linked resize never starts a scroll', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 700);
    addTearDown(tester.view.reset);
    final controller = expanded([0, 1, 2, 3, 4], active: 1);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    final pager = tester.widget<PageView>(pages).controller!;
    final progress = controller.pageProgress;
    final changes = <double?>[];
    progress.addListener(() => changes.add(progress.value?.page));
    for (final index in [1, 0, 4, 3]) {
      controller.activeTab = index;
      changes.clear();
      for (final width in [390.0, 599.0, 600.0, 1180.0]) {
        tester.view.physicalSize = Size(width, 700);
        await tester.pump();
        expect(changes, isEmpty, reason: 'tab $index at $width');
        expect(pager.position.isScrollingNotifier.value, isFalse);
        expect(pager.page, index);
        expect(progress.value!.settledIndex, index);
        expect(
          tester.getCenter(find.text('T$index')).dx,
          closeTo(width / 2, .001),
        );
      }
    }
  });

  testWidgets('reparenting on consecutive resizes keeps the last linked tab', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1180, 780);
    addTearDown(tester.view.reset);
    final controller = expanded([0, 1, 2, 3, 4]);
    final panel = Column(
      key: GlobalKey(),
      children: [
        Expanded(
          child: TabOverview<int>.builder(
            controller: controller,
            allowPageSwipes: false,
            tabBuilder: (_, tab) => Center(child: Text('T$tab')),
          ),
        ),
        const TextField(),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Builder(
            builder: (context) => MediaQuery.sizeOf(context).width >= 900
                ? Row(
                    children: [
                      const SizedBox(width: 260),
                      Expanded(child: panel),
                    ],
                  )
                : panel,
          ),
        ),
      ),
    );
    controller.activeTab = 4;
    await tester.enterText(find.byType(TextField), 'Draft');
    await tester.pumpAndSettle();
    final pager = tester.widget<PageView>(pages).controller!;
    final progress = controller.pageProgress;
    final changes = <double?>[];
    progress.addListener(() => changes.add(progress.value?.page));
    // A spring started at the narrow edge can carry enough velocity
    // through the next resize to select the previous tab.
    for (final width in [390.0, 1180.0]) {
      tester.view.physicalSize = Size(width, 780);
      await tester.pump(coastFrame);
    }
    await tester.pumpAndSettle();
    expect(controller.activeTab, 4);
    expect(progress.value!.settledIndex, 4);
    expect(pager.page, 4);
    expect(changes, isEmpty);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  for (final index in [0, 2]) {
    testWidgets('inserting at $index during cancellation keeps the origin', (
      tester,
    ) async {
      final controller = expanded([1, 2]);
      await tester.pumpWidget(app(controller, allowPageSwipes: false));
      final landings = recordLandings(controller);
      final touch = await drag(tester, bar, -600);
      await touch.cancel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      final returning = controller.pageProgress.value!;
      expect(returning.isCanceled, isTrue);
      expect(returning.isScrolling, isTrue);
      expect(returning.settledTab, 1);
      expect(controller.activeTab, 2);

      // Inserting at the front puts the origin at the page number that
      // already crossed the midpoint. PageView need not report a change.
      controller.insert(index, 3);
      if (index == 2) expect(controller.pageProgress.value, returning);
      await tester.pumpAndSettle();
      final origin = controller.tabs.indexOf(1);
      expect(landings, [origin]);
      expect(controller.activeTab, 1);
      expect(controller.pageProgress.value!.settledTab, 1);
      expect(controller.pageProgress.value!.isCanceled, isTrue);
      expect(tester.widget<PageView>(pages).controller!.page, origin);
      expect(find.text('T1').hitTestable(), findsOneWidget);
    });
  }

  group('replacing a canceled return', () {
    Future<TabOverviewController<int>> returning(WidgetTester tester) async {
      final controller = expanded([0, 1, 2, 3], active: 1);
      addTearDown(controller.dispose);
      await tester.pumpWidget(app(controller, allowPageSwipes: false));
      final touch = await drag(tester, bar, -600);
      await touch.cancel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 24));
      final progress = controller.pageProgress.value!;
      expect(progress.isCanceled, isTrue);
      expect(progress.isScrolling, isTrue);
      expect(progress.settledTab, 1);
      expect(controller.activeTab, 2);
      return controller;
    }

    for (final (method, insert) in [
      ('scrollToTab', false),
      ('scrollToTab', true),
      ('expand', true),
    ]) {
      testWidgets('$method${insert ? ' then insert' : ''}', (tester) async {
        final controller = await returning(tester);
        final progress = controller.pageProgress;
        final landings = recordLandings(controller);
        final from = progress.value!.page;
        final turn = method == 'expand'
            ? controller.expand
            : controller.scrollToTab;
        turn(3, duration: const Duration(milliseconds: 500));
        final start = progress.value!;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 24));
        expect(progress.value!.page, greaterThan(from));
        expect(progress.value!.settledTab, 1);
        expect(controller.activeTab, 2);

        if (insert) controller.insert(0, 4);
        await tester.pumpAndSettle();
        final tab = insert ? 2 : 3;
        expect(landings, [controller.tabs.indexOf(tab)]);
        expect(controller.activeTab, tab);
        expect(progress.value!.settledTab, tab);
        expect(progress.value!.isCanceled, isFalse);
        expect(find.text('T$tab').hitTestable(), findsOneWidget);
        expect(start.isScrolling, isTrue);
        expect(start.isCanceled, isFalse);
      });
    }

    testWidgets('an instant scroll stays settled', (tester) async {
      final controller = await returning(tester);
      final landings = recordLandings(controller);
      controller.scrollToTab(3, duration: Duration.zero);
      await tester.pumpAndSettle();
      expect(landings, [3]);
      expect(controller.pageProgress.value!.isScrolling, isFalse);
      expect(controller.pageProgress.value!.isCanceled, isFalse);
    });

    testWidgets('a progress listener can select another tab', (tester) async {
      final controller = await returning(tester);
      final landings = recordLandings(controller);
      final progress = controller.pageProgress;
      void select() {
        final page = progress.value;
        if (page == null || page.isCanceled || !page.isScrolling) return;
        progress.removeListener(select);
        controller.activeTab = 0;
      }

      progress.addListener(select);
      controller.scrollToTab(3);
      await tester.pumpAndSettle();
      expect(landings, [0]);
      expect(controller.activeTab, 0);
      expect(find.text('T0').hitTestable(), findsOneWidget);
    });

    testWidgets('an active tab listener can redirect during removal', (
      tester,
    ) async {
      final controller = await returning(tester);
      final landings = recordLandings(controller);
      controller.addActiveTabChangedListener(() {
        if (controller.activeTab == 1) controller.scrollToTab(2);
      });
      controller.remove(0);
      final start = controller.pageProgress.value!;
      expect(start.isScrolling, isTrue);
      expect(start.isCanceled, isFalse);
      expect(start.settledTab, 1);
      expect(start.settledIndex, 0);
      await tester.pumpAndSettle();
      expect(landings, [1]);
      expect(controller.activeTab, 2);
      expect(find.text('T2').hitTestable(), findsOneWidget);
    });
  });

  testWidgets('a linked cancellation returns to its origin across resizes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 700);
    addTearDown(tester.view.reset);
    final controller = expanded([0, 1, 2, 3, 4], active: 1);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    final landings = recordLandings(controller);
    final touch = await drag(tester, bar, -600);
    expect(controller.activeTab, 2);
    await touch.cancel();
    await tester.pump();
    for (final width in [800.0, 600.0, 400.0]) {
      tester.view.physicalSize = Size(width, 700);
      await tester.pump(const Duration(milliseconds: 48));
      final progress = controller.pageProgress.value!;
      expect(progress.isCanceled, isTrue);
      expect(progress.settledIndex, 1);
      expect(progress.page, inInclusiveRange(1, 1.7));
    }
    await tester.pumpAndSettle();
    expect(landings, [1]);
    expect(controller.activeTab, 1);
    expect(controller.pageProgress.value!.isCanceled, isTrue);
    expect(tester.widget<PageView>(pages).controller!.page, 1);
  });

  testWidgets('removing a linked bar cancels a caught fling before drag', (
    tester,
  ) async {
    final controller = expanded([0, 1, 2, 3], active: 1);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    final landings = recordLandings(controller);
    await tester.fling(bar, const Offset(-160, 0), 7000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final caught = controller.pageProgress.value!.page;
    expect(caught, greaterThan(1.5));
    final hold = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 48));
    expect(controller.pageProgress.value!.page, caught);
    await tester.pumpWidget(
      app(controller, allowPageSwipes: false, showBar: false),
    );
    await hold.up();
    await tester.pumpAndSettle();
    expect(landings, [1]);
    expect(controller.activeTab, 1);
    expect(controller.pageProgress.value!.isCanceled, isTrue);
  });

  testWidgets('holding exactly over an intermediate page is not a landing', (
    tester,
  ) async {
    final controller = expanded([0, 1, 2]);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    controller.scrollToTab(
      2,
      duration: const Duration(seconds: 1),
      curve: Curves.linear,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final hold = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 400));
    final progress = controller.pageProgress;
    expect(progress.value!.page, 1);
    expect(progress.value!.settledIndex, 0);
    expect(progress.value!.isScrolling, isTrue);
    await hold.up();
    await tester.pumpAndSettle();
    expect(progress.value!.settledIndex, 1);
    expect(progress.value!.isScrolling, isFalse);
  });

  for (final moved in [false, true]) {
    testWidgets('canceling a linked ${moved ? 'drag' : 'hold'} during a '
        'fling restores only the original page', (tester) async {
      final controller = expanded([0, 1, 2, 3, 4], active: 1);
      await tester.pumpWidget(app(controller, allowPageSwipes: false));
      final progress = controller.pageProgress;
      final landings = recordLandings(controller);
      await tester.fling(bar, const Offset(-160, 0), 7000);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(progress.value!.page, greaterThan(1.5));
      final caught = progress.value!.page;
      final touch = await tester.startGesture(tester.getCenter(bar));
      await tester.pump(const Duration(milliseconds: 80));
      expect(progress.value!.page, caught);
      if (moved) {
        await touch.moveBy(const Offset(-30, 0));
        await touch.moveBy(const Offset(-80, 0));
        final pager = tester.widget<PageView>(pages).controller!;
        final extent =
            pager.position.viewportDimension * pager.viewportFraction;
        expect(progress.value!.page, closeTo(caught + 80 / extent, .001));
      }
      await touch.cancel();
      await tester.pumpAndSettle();
      expect(landings, [1]);
      expect(controller.activeTab, 1);
      expect(progress.value!.isCanceled, isTrue);
    });
  }

  testWidgets('multi-page flings respect scroll behavior and stay bar-only', (
    tester,
  ) async {
    final controller = expanded([0, 1, 2, 3]);
    await tester.pumpWidget(
      app(
        controller,
        allowPageSwipes: false,
        scrollBehavior: const MaterialScrollBehavior().copyWith(
          physics: const NeverScrollableScrollPhysics(),
        ),
      ),
    );
    const flick = Offset(-160, 0);
    await tester.fling(bar, flick, 7000);
    await tester.pumpAndSettle();
    expect(controller.activeTab, 0);

    await tester.pumpWidget(app(controller));
    await tester.fling(pages, flick, 7000);
    await tester.pumpAndSettle();
    expect(controller.activeTab, 1);

    var commits = 0;
    await tester.pumpWidget(
      app(controller, allowPageSwipes: false, onTrailingSwipe: () => commits++),
    );
    await tester.fling(bar, flick, 7000);
    await tester.pumpAndSettle();
    expect(controller.activeTab, 2);
    expect(commits, 0);
  });

  testWidgets('disabled page swipes ignore touch, trackpad and wheel input', (
    tester,
  ) async {
    final controller = expanded([1, 2]);
    await tester.pumpWidget(app(controller, allowPageSwipes: false));
    await tester.pumpAndSettle();
    var changes = 0;
    controller.pageProgress.addListener(() => changes++);
    await tester.fling(pages, const Offset(-600, 0), 1500);
    final center = tester.getCenter(pages);
    final pad = await tester.startGesture(
      center,
      kind: PointerDeviceKind.trackpad,
    );
    await pad.panZoomUpdate(center, pan: const Offset(-40, 0));
    await pad.panZoomUpdate(center, pan: const Offset(-660, 0));
    await pad.panZoomEnd();
    await tester.sendEventToBinding(
      PointerScrollEvent(position: center, scrollDelta: const Offset(650, 0)),
    );
    await tester.pumpAndSettle();
    expect(changes, 0);
    expect(controller.activeTab, 1);

    controller.activeTab = 2;
    await tester.pumpAndSettle();
    expect(find.text('T2').hitTestable(), findsOneWidget);
    controller.scrollToTab(1);
    await tester.pumpAndSettle();
    expect(controller.pageProgress.value!.settledTab, 1);

    await tester.pumpWidget(app(controller));
    await tester.fling(pages, const Offset(-600, 0), 1500);
    await tester.pumpAndSettle();
    expect(controller.activeTab, 2);
  });

  for (final direction in TextDirection.values) {
    testWidgets('only the bar turns pages and commits in $direction', (
      tester,
    ) async {
      final controller = expanded([1, 2]);
      var commits = 0;
      await tester.pumpWidget(
        app(
          controller,
          allowPageSwipes: false,
          direction: direction,
          onTrailingSwipe: () => commits++,
        ),
      );
      final sign = direction == TextDirection.ltr ? -1.0 : 1.0;
      await tester.fling(bar, Offset(sign * 180, 0), 1200);
      await tester.pumpAndSettle();
      expect(controller.pageProgress.value!.settledTab, 2);

      final direct = await drag(tester, pages, sign * 600);
      expect(controller.pageProgress.value!.trailingProgress, 0);
      await direct.up();
      await tester.pumpAndSettle();
      final linked = await drag(tester, bar, sign * 600);
      expect(controller.pageProgress.value!.trailingProgress, greaterThan(.5));
      await linked.cancel();
      await tester.pumpAndSettle();
      expect(commits, 0);
      expect(controller.pageProgress.value!.isCanceled, isTrue);
      await tester.fling(bar, Offset(sign * 180, 0), 1200);
      await tester.pumpAndSettle();
      expect(commits, 1);
      expect(controller.pageProgress.value!.settledTab, 2);
    });
  }

  testWidgets('disabled page swipes leave controls, lists and pulls alone', (
    tester,
  ) async {
    final controller = expanded([1, 2]);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: TabOverview<int>.builder(
            controller: controller,
            allowPageSwipes: false,
            pullToCollapse: true,
            tabThumbnailBuilder: (_, tab) => Text('T$tab'),
            tabBuilder: (_, _) => Column(
              children: [
                TextButton(onPressed: () => taps++, child: const Text('Title')),
                Expanded(
                  child: ListView.builder(
                    itemExtent: 80,
                    itemBuilder: (_, i) => Text('Row $i'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Title'));
    expect(taps, 1);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Row 0').hitTestable(), findsNothing);
    expect(controller.expanded, isTrue);
    await tester.drag(find.text('Title'), const Offset(0, 150));
    await tester.pumpAndSettle();
    expect(controller.overview, isTrue);
  });

  testWidgets('a focused sibling can follow the pager through a resize', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 700);
    addTearDown(tester.view.reset);
    final controller = expanded([1, 2]);
    final progress = controller.pageProgress;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: TabOverview<int>.builder(
                  controller: controller,
                  tabBuilder: (_, tab) => Center(child: Text('T$tab')),
                ),
              ),
              ValueListenableBuilder<TabPageProgress<int>?>(
                valueListenable: progress,
                builder: (_, page, _) => TextField(
                  decoration: InputDecoration(
                    labelText: 'Editor ${page?.settledTab}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'draft');
    await tester.pumpAndSettle();
    final phases = <SchedulerPhase>[];
    progress.addListener(() => phases.add(tester.binding.schedulerPhase));
    tester.view.physicalSize = const Size(320, 700);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(phases, isNotEmpty);
    expect(phases, isNot(contains(SchedulerPhase.persistentCallbacks)));
    expect(progress.value!.isScrolling, isFalse);
    expect(progress.value!.settledTab, 1);
    expect(find.text('draft'), findsOneWidget);
  });

  for (final remove in [false, true]) {
    testWidgets('a resize cannot replay progress after a '
        '${remove ? 'removal' : 'jump'}', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 700);
      addTearDown(tester.view.reset);
      final controller = expanded([1, 2, 3], active: 2);
      await tester.pumpWidget(app(controller));
      await tester.pumpAndSettle();
      final progress = controller.pageProgress;
      final changes = <TabPageProgress<int>?>[];
      progress.addListener(() => changes.add(progress.value));

      // Run ahead of the notification queued by the pager's layout.
      tester.binding.addPostFrameCallback((_) {
        expect(progress.value!.isScrolling, isTrue);
        expect(changes, isEmpty);
        if (remove) {
          controller.remove(1);
        } else {
          controller.activeTab = 3;
        }
        expect(changes, hasLength(1));
      });
      tester.view.physicalSize = const Size(320, 700);
      await tester.pumpAndSettle();
      expect(changes, [progress.value]);
      expect(progress.value!.settledTab, remove ? 2 : 3);
      expect(progress.value!.page, remove ? 0 : 2);
      expect(progress.value!.isScrolling, isFalse);
    });
  }

  testWidgets('disposal drops a pending detach notification', (tester) async {
    final controller = expanded([1]);
    await tester.pumpWidget(app(controller));
    await tester.pumpAndSettle();
    var notifications = 0;
    controller.pageProgress.addListener(() => notifications++);
    tester.binding.addPostFrameCallback((_) => controller.dispose());
    await tester.pumpWidget(const SizedBox());
    expect(notifications, 0);
  });

  for (final (name, from) in [('page', pages), ('bar', bar)]) {
    testWidgets('the $name drags the pager and settles the editor only once', (
      tester,
    ) async {
      final controller = expanded([10, 20, 30]);
      final progress = controller.pageProgress;
      final changes = <int?>[];
      controller.addListener(() => changes.add(controller.activeTab));
      expect(progress.value, isNull);
      await tester.pumpWidget(app(controller));
      await tester.pumpAndSettle();
      expect(progress.value!.page, 0);
      final gesture = await drag(tester, from, -180);
      expect(progress.value!.isScrolling, isTrue);
      final first = progress.value!.page;
      expect(first, inExclusiveRange(.1, .3));
      expect(changes, isEmpty);

      await gesture.moveBy(const Offset(-400, 0));
      expect(progress.value!.page, greaterThan(first));
      await tester.pump();
      expect(progress.value!.settledIndex, 0);
      expect(find.text('Editor 10'), findsOneWidget);
      expect(changes, [20]);
      expect(pages, findsOneWidget);
      expect(
        tester.widget<PageView>(pages).controller!.page,
        progress.value!.page,
      );
      await gesture.up();
      await tester.pump();
      expect(progress.value!.isScrolling, isTrue);
      await tester.pumpAndSettle();
      expect(progress.value!.isScrolling, isFalse);
      expect(progress.value!.settledIndex, 1);
      expect(progress.value!.page, 1);
      expect(find.text('Editor 20'), findsOneWidget);
      expect(changes, [20]);
    });

    testWidgets('$name pointer cancellation returns past the midpoint', (
      tester,
    ) async {
      final controller = expanded([1, 2]);
      await tester.pumpWidget(app(controller));
      final gesture = await drag(tester, from, -600);
      expect(controller.activeTab, 2);
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(controller.activeTab, 1);
      expect(controller.pageProgress.value!.page, 0);
      expect(controller.pageProgress.value!.isCanceled, isTrue);
      expect(controller.pageProgress.value!.isScrolling, isFalse);
    });

    testWidgets('the $name can reverse, cancel or commit a trailing swipe', (
      tester,
    ) async {
      final controller = expanded([5]);
      final progress = controller.pageProgress;
      var commits = 0;
      await tester.pumpWidget(
        app(controller, onTrailingSwipe: () => commits++),
      );
      for (final end in ['reverse', 'cancel', 'commit']) {
        final gesture = await drag(tester, from, -600);
        expect(progress.value!.trailingProgress, inExclusiveRange(.6, .8));
        expect(progress.value!.edgeDisplacement, 0);
        expect(progress.value!.isCanceled, isFalse);
        expect(find.text('+'), findsOneWidget);
        expect(controller.activeTab, 5);
        expect(controller.tabs, [5]);
        expect(commits, 0);
        if (end == 'reverse') {
          await gesture.moveBy(const Offset(480, 0));
          await tester.pump();
          expect(progress.value!.trailingProgress, lessThan(.3));
        }
        if (end == 'cancel') {
          await gesture.cancel();
        } else {
          await gesture.up();
        }
        await tester.pumpAndSettle();
        expect(commits, end == 'commit' ? 1 : 0);
        expect(controller.tabs, [5]);
        expect(progress.value!.isScrolling, isFalse);
        expect(progress.value!.trailingProgress, 0);
        expect(progress.value!.settledTab, 5);
      }
      controller.collapse();
      await tester.pumpAndSettle();
      expect(controller.isTransitioning, isFalse);
      expect(progress.value, isNull);
      expect(find.text('T5'), findsOneWidget);
      expect(find.text('+'), findsNothing);
    });
  }

  testWidgets('a short fling uses pager physics, also in RTL', (tester) async {
    final controller = expanded([1, 2]);
    await tester.pumpWidget(app(controller, direction: TextDirection.rtl));
    await tester.fling(bar, const Offset(180, 0), 1200);
    await tester.pumpAndSettle();
    expect(controller.activeTab, 2);
    expect(controller.pageProgress.value!.page, 1);
    await tester.fling(pages, const Offset(-180, 0), 1200);
    await tester.pumpAndSettle();
    expect(controller.activeTab, 1);
  });

  testWidgets('instant scrolling settles a cancellation and a selection', (
    tester,
  ) async {
    final controller = TabOverviewController<int>(
      initialTabs: [1, 2],
      initialMode: TabOverviewMode.expanded,
      scrollTransition: const TabTransition(duration: Duration.zero),
    );
    await tester.pumpWidget(app(controller));
    final gesture = await drag(tester, bar, -600);
    await gesture.cancel();
    expect(controller.activeTab, 1);
    expect(controller.pageProgress.value!.isCanceled, isTrue);
    controller.scrollToTab(2);
    await tester.pumpAndSettle();
    expect(controller.activeTab, 2);
    expect(controller.pageProgress.value!.settledTab, 2);
    expect(controller.pageProgress.value!.isCanceled, isFalse);
  });

  testWidgets('programmatic paging keeps its origin across intermediate tabs', (
    tester,
  ) async {
    final controller = expanded([0, 1, 2]);
    final progress = controller.pageProgress;
    await tester.pumpWidget(app(controller));
    controller.scrollToTab(
      2,
      duration: const Duration(seconds: 1),
      curve: Curves.linear,
    );
    expect(progress.value!.isScrolling, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(controller.activeTab, 1);
    expect(progress.value!.page, closeTo(1, .01));
    expect(progress.value!.settledTab, 0);
    await tester.pumpAndSettle();
    expect(progress.value!.isScrolling, isFalse);
    expect(progress.value!.settledTab, 2);
    controller.expand(0);
    expect(progress.value!.isScrolling, isTrue);
    await tester.pumpAndSettle();
    expect(progress.value!.settledIndex, 0);
    controller.activeTab = 1;
    expect(progress.value!.page, 1);
    expect(progress.value!.isScrolling, isFalse);
  });

  testWidgets('the trailing swipe can add a real tab and rearm', (
    tester,
  ) async {
    final controller = expanded([1]);
    await tester.pumpWidget(
      app(
        controller,
        onTrailingSwipe: () {
          final tab = controller.tabs.length + 1;
          controller.add(tab);
          controller.activeTab = tab;
        },
      ),
    );
    for (final tab in [2, 3]) {
      await tester.fling(bar, const Offset(-220, 0), 1400);
      await tester.pumpAndSettle();
      expect(controller.tabs.length, tab);
      expect(controller.activeTab, tab);
      expect(controller.pageProgress.value!.settledTab, tab);
      expect(find.text('T$tab').hitTestable(), findsOneWidget);
    }
  });

  for (final action in ['no change', 'select', 'animate', 'dispose']) {
    testWidgets('recovering from a trailing callback error: $action', (
      tester,
    ) async {
      final controller = expanded([1, 2], active: 2);
      final failure = StateError('Could not open a tab');
      final errors = <Object>[];
      await tester.pumpWidget(
        app(
          controller,
          onTrailingSwipe: () {
            if (action == 'select') controller.activeTab = 1;
            if (action == 'animate') controller.scrollToTab(1);
            if (action == 'dispose') controller.dispose();
            throw failure;
          },
        ),
      );
      // Release at the end so the settle microtask runs in this error zone.
      final gesture = await drag(tester, bar, -950);
      await runZonedGuarded(gesture.up, (error, _) => errors.add(error));
      if (action == 'dispose') await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(errors, [same(failure)]);
      if (action == 'dispose') return;
      final tab = action == 'no change' ? 2 : 1;
      expect(controller.pageProgress.value!.isScrolling, isFalse);
      expect(controller.pageProgress.value!.trailingProgress, 0);
      expect(controller.pageProgress.value!.settledTab, tab);
      expect(find.text('T$tab').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('holding and releasing the return does not commit again', (
    tester,
  ) async {
    final controller = expanded([1]);
    var commits = 0;
    await tester.pumpWidget(app(controller, onTrailingSwipe: () => commits++));
    final gesture = await drag(tester, pages, -950);
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(commits, 1);
    final hold = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      controller.pageProgress.value!.trailingProgress,
      inExclusiveRange(.5, 1),
    );
    await hold.up();
    await tester.pumpAndSettle();
    expect(commits, 1);
    expect(controller.pageProgress.value!.isScrolling, isFalse);
    expect(controller.pageProgress.value!.page, 0);
  });

  testWidgets('a jump to a newly added page and a swipe back agree', (
    tester,
  ) async {
    final controller = expanded([1]);
    await tester.pumpWidget(app(controller));
    controller.add(2);
    controller.activeTab = 2;
    await tester.pumpAndSettle();
    expect(controller.pageProgress.value!.page, 1);
    expect(find.text('T2').hitTestable(), findsOneWidget);
    await tester.fling(bar, const Offset(300, 0), 1400);
    await tester.pumpAndSettle();
    expect(controller.activeTab, 1);
    expect(controller.pageProgress.value!.settledTab, 1);
  });

  testWidgets('a programmatic scroll interrupts the trailing swipe', (
    tester,
  ) async {
    final controller = expanded([1, 2], active: 2);
    var commits = 0;
    await tester.pumpWidget(app(controller, onTrailingSwipe: () => commits++));
    final gesture = await drag(tester, bar, -680);
    controller.scrollToTab(1);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(commits, 0);
    expect(controller.pageProgress.value!.isScrolling, isFalse);
    expect(controller.pageProgress.value!.settledTab, 1);
  });

  testWidgets('no trailing page by default, even with a builder', (
    tester,
  ) async {
    final controller = expanded([]);
    await tester.pumpWidget(app(controller));
    await tester.drag(bar, const Offset(-700, 0));
    expect(controller.pageProgress.value, isNull);
    controller.add(1);
    await tester.pumpAndSettle();
    for (final from in [bar, pages]) {
      final gesture = await drag(tester, from, -650);
      expect(controller.pageProgress.value!.page, 0);
      expect(find.text('+'), findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
    }
    controller.remove(1);
    await tester.pumpAndSettle();
    expect(controller.pageProgress.value, isNull);
  });

  testWidgets(
    'changes to the tabs interrupt a drag and follow the active tab',
    (tester) async {
      final controller = expanded([1, 2], active: 2);
      var commits = 0;
      await tester.pumpWidget(
        app(controller, onTrailingSwipe: () => commits++),
      );
      final gesture = await drag(tester, bar, -600);
      controller.insert(0, 0);
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(commits, 0);
      expect(controller.pageProgress.value!.settledIndex, 2);
      expect(controller.pageProgress.value!.page, 2);
      expect(controller.pageProgress.value!.isScrolling, isFalse);

      final back = await drag(tester, pages, 550);
      expect(controller.activeTab, 1);
      controller.remove(2);
      await back.up();
      await tester.pumpAndSettle();
      expect(controller.pageProgress.value!.settledTab, 1);
      expect(controller.pageProgress.value!.page, 1);
      expect(find.text('T1').hitTestable(), findsOneWidget);
    },
  );

  testWidgets('a grid reorder is reflected when the pages attach again', (
    tester,
  ) async {
    final controller = expanded([1, 2], active: 2);
    await tester.pumpWidget(app(controller));
    controller.collapse();
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('T2')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(tester.getCenter(find.text('T1')));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.tabs, [2, 1]);
    expect(controller.pageProgress.value, isNull);
    controller.expand(2);
    await tester.pumpAndSettle();
    expect(controller.pageProgress.value!.settledIndex, 0);
    expect(controller.pageProgress.value!.settledTab, 2);
  });

  testWidgets('swap, detach and reattach during a linked drag', (tester) async {
    final first = expanded([1, 2], active: 2);
    final second = expanded([7, 8, 9], active: 9);
    var commits = 0;
    await tester.pumpWidget(app(first, onTrailingSwipe: () => commits++));
    final gesture = await drag(tester, bar, -620);
    await tester.pumpWidget(app(second));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(first.pageProgress.value, isNull);
    expect(commits, 0);
    expect(second.pageProgress.value!.settledTab, 9);
    expect(find.text('T9').hitTestable(), findsOneWidget);

    final back = await drag(tester, bar, 230);
    await tester.pumpWidget(app(second, showOverview: false));
    await back.up();
    await tester.pumpAndSettle();
    expect(second.pageProgress.value, isNull);
    await tester.pumpWidget(app(second));
    await tester.pumpAndSettle();
    expect(second.pageProgress.value!.page, 2);
    expect(second.pageProgress.value!.isScrolling, isFalse);
  });

  testWidgets('removing only the drag surface cancels its drag', (
    tester,
  ) async {
    final controller = expanded([1]);
    var commits = 0;
    void commit() => commits++;
    await tester.pumpWidget(app(controller, onTrailingSwipe: commit));
    final gesture = await drag(tester, bar, -610);
    await tester.pumpWidget(
      app(controller, onTrailingSwipe: commit, showBar: false),
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(commits, 0);
    expect(controller.pageProgress.value!.page, 0);
    expect(controller.pageProgress.value!.isScrolling, isFalse);
  });

  testWidgets('turning off the destination backs out a drag', (tester) async {
    final controller = expanded([1]);
    var commits = 0;
    await tester.pumpWidget(app(controller));
    await tester.pumpWidget(app(controller, onTrailingSwipe: () => commits++));
    final gesture = await drag(tester, pages, -610);
    expect(controller.pageProgress.value!.trailingProgress, greaterThan(.5));
    await tester.pumpWidget(app(controller));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(commits, 0);
    expect(controller.pageProgress.value!.page, 0);
    expect(controller.pageProgress.value!.isScrolling, isFalse);
    expect(find.text('T1').hitTestable(), findsOneWidget);
  });

  for (final remove in [true, false]) {
    testWidgets('${remove ? 'removal' : 'collapse'} with only the '
        'trailing page on screen leaves no flight waiting', (tester) async {
      final controller = expanded([1, 2], active: 2);
      var commits = 0;
      await tester.pumpWidget(
        app(controller, onTrailingSwipe: () => commits++),
      );
      final gesture = await drag(tester, pages, -950);
      expect(controller.pageProgress.value!.trailingProgress, 1);
      if (remove) {
        controller.remove(2);
      } else {
        controller.collapse();
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(commits, 0);
      expect(controller.pageProgress.value, isNull);
      expect(controller.isTransitioning, isFalse);
      expect(find.text('T1').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('disposing during a swipe prevents late callbacks', (
    tester,
  ) async {
    final controller = expanded([1]);
    var commits = 0;
    await tester.pumpWidget(app(controller, onTrailingSwipe: () => commits++));
    final progress = controller.pageProgress;
    final gesture = await drag(tester, bar, -650);
    await gesture.up();
    controller.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(commits, 0);
    expect(() => progress.addListener(() {}), throwsFlutterError);
  });
}
