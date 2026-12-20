import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tab_overview/tab_overview.dart';

import 'support.dart';

// A tab's title: red on its thumbnail, blue on its page, of one shape on
// both, and a green part only its page has.
const _thumbnailTitle = Color(0xFFFF0000);
const _pageTitle = Color(0xFF0000FF);
const _pageOnly = Color(0xFF00FF00);

// Where the parts are, on an 800 by 600 overview of the default grid, whose
// cells are 261 by 196: the title 10 pixels into a thumbnail's top left, at
// 60 by 30, and 40 pixels into the page's bottom right, at 120 by 60.
const _thumbnailTitleRect = Rect.fromLTWH(10, 10, 60, 30);
const _pageTitleRect = Rect.fromLTWH(640, 500, 120, 60);
const _pageOnlyRect = Rect.fromLTWH(40, 40, 100, 50);

final _screen = GlobalKey();

Widget _box(Color color, Size size) => SizedBox.fromSize(
  size: size,
  child: ColoredBox(color: color),
);

// The overview of [tabs], each with its title on its thumbnail and page.
Future<TabOverviewController<int>> pumpOverview(
  WidgetTester tester, {
  List<int> tabs = const [0],
  bool Function(Object tag)? flies,
  Color pageTitle = _pageTitle,
  bool globalTitle = false,
  bool placeholder = false,
}) async {
  final controller = TabOverviewController<int>(initialTabs: tabs);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _screen,
      child: MaterialApp(
        // Its red would count as the title's.
        debugShowCheckedModeBanner: false,
        home: TabOverview<int>.builder(
          controller: controller,
          flies: flies,
          topBarBuilder: !globalTitle
              ? null
              : (_, tab) => tab == null
                    ? const SizedBox.shrink()
                    : Align(
                        alignment: Alignment.topRight,
                        heightFactor: 1,
                        child: TabHero(
                          tag: 'title',
                          child: _box(pageTitle, _pageTitleRect.size),
                        ),
                      ),
          tabThumbnailBuilder: (context, tab) => Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: placeholder
                  ? TabHero.placeholder(
                      tag: 'title',
                      size: _thumbnailTitleRect.size,
                    )
                  : TabHero(
                      tag: 'title',
                      child: _box(_thumbnailTitle, _thumbnailTitleRect.size),
                    ),
            ),
          ),
          tabBuilder: (context, tab) => Stack(
            children: [
              if (!globalTitle)
                Positioned(
                  right: 40,
                  bottom: 40,
                  child: TabHero(
                    tag: 'title',
                    child: _box(pageTitle, _pageTitleRect.size),
                  ),
                ),
              Positioned(
                left: 40,
                top: 40,
                child: TabHero(
                  tag: 'only on page',
                  child: _box(_pageOnly, _pageOnlyRect.size),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

// The title's pixels: red, blue, or the two fading into each other, on the
// screen's black.
bool _isTitle(int r, int g, int b) => g < 40 && r + b > 120;

bool _isPageOnly(int r, int g, int b) => g > 40 && r < 40 && b < 40;

// How far [rect]'s center is along the way from [from]'s to [to]'s, and how
// far off that line.
(double, double) _alongTheWay(Rect rect, Rect from, Rect to) {
  final way = to.center - from.center;
  final traveled = rect.center - from.center;
  final along =
      (traveled.dx * way.dx + traveled.dy * way.dy) / way.distanceSquared;
  final off = (traveled - way * along).distance;
  return (along, off);
}

// Pumps the frames of the flight under way, and checks on each that the
// title shows once, in one box, on its way from [from] to [to].
Future<void> expectTitleFlies(
  WidgetTester tester,
  TabOverviewController<int> controller, {
  required Rect from,
  required Rect to,
}) async {
  final ways = await pumpFlight(tester, controller, () async {
    final title = (await ScreenPixels.capture(tester, _screen)).where(_isTitle);
    final bounds = title.bounds!;
    // One box: not the title also zooming with the tab's page or thumbnail.
    expect(
      title.count,
      greaterThan(bounds.width * bounds.height * .9),
      reason: 'the title shows in more than one place at $bounds',
    );
    final (along, off) = _alongTheWay(bounds, from, to);
    expect(off, lessThan(3), reason: 'off its way at $bounds');
    return along;
  });
  expect(ways.length, greaterThan(5));
  expect(ways.first, lessThan(.2));
  expect(ways.last, greaterThan(.8));
}

void main() {
  testWidgets(
    'a page control starts fading on takeoff and fades back to its placeholder',
    (tester) async {
      final tabs = await pumpOverview(
        tester,
        globalTitle: true,
        placeholder: true,
      );
      Future<int> blueInk() async {
        final screen = await ScreenPixels.capture(tester, _screen);
        final blue = screen.where((r, g, b) => b > r + 1 && b > g + 1);
        final point = blue.bounds?.center;
        if (point == null) return 0;
        final (r, _, b) = screen.at(point.dx.floor(), point.dy.floor());
        return b - r;
      }

      expect(await blueInk(), 0);
      tabs.expand(0);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(await blueInk(), inExclusiveRange(0, 255));
      await tester.pumpAndSettle();
      expect(await blueInk(), 255);
      tabs.collapse();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(await blueInk(), inExclusiveRange(0, 255));
      await tester.pumpAndSettle();
      expect(await blueInk(), 0);
    },
  );
  testWidgets('the thumbnail flies back from the pulled header position', (
    tester,
  ) async {
    final tabs = await pumpOverview(tester, globalTitle: true);
    const header = Rect.fromLTWH(680, 0, 120, 60);
    tabs.expand(0);
    await expectTitleFlies(tester, tabs, from: _thumbnailTitleRect, to: header);
    await tester.pumpAndSettle();
    tabs.setPageLift(40);
    await tester.pump();
    Future<Rect> painted() async {
      final part = (await ScreenPixels.capture(
        tester,
        _screen,
      )).where(_isTitle);
      final rect = part.bounds!;
      expect(part.count, greaterThan(rect.width * rect.height * .9));
      return rect;
    }

    final held = await painted();
    expect(held.width, closeTo(header.width * .92, 1));
    expect(held.bottom, closeTo(300 * .08 - 40 + header.height * .92, 1));
    tabs.collapse();
    await tester.pump();
    expect(await painted(), held);
    final frames = await pumpFlight(tester, tabs, painted);
    expect(frames.any((rect) => rect.left > 200 && rect.right < 600), isTrue);
    expect(await painted(), _thumbnailTitleRect);
  });
  testWidgets('a pulled part takes off at its painted size and diverts once', (
    tester,
  ) async {
    final controller = await pumpOverview(tester);
    controller.expand(0);
    await tester.pumpAndSettle();
    Future<Rect> title() async =>
        (await ScreenPixels.capture(tester, _screen)).where(_isTitle).bounds!;

    controller.setPageLift(25);
    await tester.pump();
    final held = await title();
    expect(held, const Rect.fromLTWH(628, 465, 114, 57));
    // The last pointer move and release can arrive in the same frame.
    controller.setPageLift(90);
    controller.collapse();
    await tester.pump();
    expect(await title(), held);
    await tester.pump();
    expect(await title(), held);
    await pumpFrames(tester, 6);
    final turning = await title();
    expect(turning.width, inExclusiveRange(60, held.width));
    controller.expand(0);
    await tester.pump();
    expect(await title(), turning);
    await tester.pump();
    expect(await title(), turning);
    await tester.pumpAndSettle();
    expect(await title(), _pageTitleRect);
  });

  testWidgets('delegating all app heroes still flies the tab and its parts', (
    tester,
  ) async {
    final controller = await pumpOverview(tester, flies: (_) => false);
    controller.expand(0);
    await expectTitleFlies(
      tester,
      controller,
      from: _thumbnailTitleRect,
      to: _pageTitleRect,
    );
    expect(controller.isTransitioning, isFalse);
  });

  testWidgets('a tab hero flies on its own from its thumbnail to its page, '
      'and lands there', (tester) async {
    final controller = await pumpOverview(tester);

    controller.expand(0);
    await expectTitleFlies(
      tester,
      controller,
      from: _thumbnailTitleRect,
      to: _pageTitleRect,
    );

    await tester.pumpAndSettle();
    final title = (await ScreenPixels.capture(tester, _screen)).where(_isTitle);
    expect(title.bounds, _pageTitleRect);
  });

  testWidgets('a tab hero flies back to its thumbnail as the tab collapses', (
    tester,
  ) async {
    final controller = await pumpOverview(tester);
    controller.expand(0);
    await tester.pumpAndSettle();

    controller.collapse();
    await expectTitleFlies(
      tester,
      controller,
      from: _pageTitleRect,
      to: _thumbnailTitleRect,
    );

    await tester.pumpAndSettle();
    final title = (await ScreenPixels.capture(tester, _screen)).where(_isTitle);
    expect(title.bounds, _thumbnailTitleRect);
  });

  testWidgets('a title turns back from where it was as its tab expanded', (
    tester,
  ) async {
    // Translucent like the edge of a glyph: another copy under it would show.
    final controller = await pumpOverview(
      tester,
      pageTitle: const Color(0xCC0000FF),
    );

    Future<({Rect bounds, (int, int, int) color})> title() async {
      final pixels = await ScreenPixels.capture(tester, _screen);
      final painted = pixels.where(_isTitle);
      final bounds = painted.bounds!;
      expect(painted.count, greaterThan(bounds.width * bounds.height * .9));
      final center = bounds.center;
      return (
        bounds: bounds,
        color: pixels.at(center.dx.toInt(), center.dy.toInt()),
      );
    }

    controller.expand(0);
    await pumpFrames(tester, 10);
    final before = await title();
    final (along, _) = _alongTheWay(
      before.bounds,
      _thumbnailTitleRect,
      _pageTitleRect,
    );
    expect(along, inExclusiveRange(.2, .8));

    // Switch, then paint the diverted flight without advancing the clock.
    // The title keeps both its own bounds and the blend it showed there.
    controller.collapse();
    await tester.pump();
    expect(await title(), before);
    await tester.pump();
    expect(await title(), before);

    // The title carries on at its old speed before turning back.
    await tester.pump(oneFrame);
    expect((await title()).bounds.left, greaterThan(before.bounds.left));
    await pumpFrames(tester, 12);
    expect(
      (await title()).bounds.left,
      inExclusiveRange(_thumbnailTitleRect.left, before.bounds.left),
    );
    await tester.pumpAndSettle();
    expect((await title()).bounds, _thumbnailTitleRect);
    expect(controller.isTransitioning, isFalse);
  });

  testWidgets('a part only the page has zooms and fades in with the page, '
      'rather than flying', (tester) async {
    final controller = await pumpOverview(tester);

    controller.expand(0);
    final frames = await pumpFlight(tester, controller, () async {
      final pixels = await ScreenPixels.capture(tester, _screen);
      final bounds = pixels.where(_isPageOnly).bounds;
      if (bounds == null) return (smaller: false, faded: false);
      final (_, g, _) = pixels.at(
        bounds.center.dx.toInt(),
        bounds.center.dy.toInt(),
      );
      return (smaller: bounds.width < _pageOnlyRect.width - 2, faded: g < 240);
    });
    expect(frames.any((frame) => frame.smaller), isTrue);
    expect(frames.any((frame) => frame.faded), isTrue);

    await tester.pumpAndSettle();
    final part = (await ScreenPixels.capture(
      tester,
      _screen,
    )).where(_isPageOnly);
    expect(part.bounds, _pageOnlyRect);
  });

  testWidgets('tab heroes of one tag pair within their own tab only', (
    tester,
  ) async {
    await pumpOverview(tester, tabs: [0, 1, 2]);

    // Each thumbnail shows its title. Paired across tabs, all but one would
    // hide behind the last.
    final pixels = await ScreenPixels.capture(tester, _screen);
    for (final left in [0.0, 269.0, 538.0]) {
      final center = _thumbnailTitleRect.shift(Offset(left, 0)).center;
      final (r, g, b) = pixels.at(center.dx.toInt(), center.dy.toInt());
      expect((r, g, b), (255, 0, 0), reason: 'the title at $center');
    }
  });

  testWidgets('a part whose widget grows as it flies flies at its new size', (
    tester,
  ) async {
    // The title: one row on the thumbnail, then two, and one row on the page,
    // twice as big.
    final rows = ValueNotifier(1);
    addTearDown(rows.dispose);
    final controller = TabOverviewController<int>(initialTabs: [0]);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _screen,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: TabOverview<int>.builder(
            controller: controller,
            tabThumbnailBuilder: (context, tab) => Align(
              alignment: Alignment.topLeft,
              child: TabHero(
                tag: 'title',
                child: ValueListenableBuilder(
                  valueListenable: rows,
                  builder: (context, rows, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var row = 0; row < rows; row++)
                        _box(_thumbnailTitle, const Size(60, 10)),
                    ],
                  ),
                ),
              ),
            ),
            tabBuilder: (context, tab) => Align(
              alignment: Alignment.bottomRight,
              child: TabHero(
                tag: 'title',
                child: _box(_pageTitle, const Size(120, 20)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    controller.expand(0);
    await tester.pumpAndSettle();

    controller.collapse();
    await tester.pump();
    await pumpFrames(tester, 5);
    // A second row comes as the title flies: laid out at the size it was,
    // the title would overflow it. Now of another shape than the page's, it
    // flies at its own width, its rows as wide as they are, rather than
    // stretched to the part as a copy of the page's would be.
    rows.value = 2;
    await pumpFrames(tester, 3);
    final title = (await ScreenPixels.capture(
      tester,
      _screen,
    )).where((r, g, b) => r > 20 && g < 20 && b < r);
    expect(title.bounds!.width, lessThan(64));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  // Four words of 40 wide, or [count], in [color], wrapped as wide as the
  // words are given.
  Widget words(Color color, {int count = 4}) => Wrap(
    children: [
      for (var word = 0; word < count; word++) _box(color, const Size(40, 10)),
    ],
  );

  testWidgets('a translucent title keeps its lines and blend on each turn '
      'as the window changes width', (tester) async {
    final controller = TabOverviewController<int>(initialTabs: [0]);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 600);
    addTearDown(tester.view.reset);

    // When the window narrows, the title wraps on its thumbnail first,
    // then on its page. Neither can change the copy already in flight.
    Widget title(BuildContext context, double breakpoint, Color color) =>
        SizedBox(
          width: MediaQuery.sizeOf(context).width < breakpoint ? 80 : 160,
          child: TabHero(tag: 'title', child: words(color)),
        );
    await tester.pumpWidget(
      RepaintBoundary(
        key: _screen,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: TabOverview<int>.builder(
            controller: controller,
            tabThumbnailBuilder: (context, _) => Align(
              alignment: Alignment.topLeft,
              child: title(context, 750, const Color(0xCCFF0000)),
            ),
            tabBuilder: (context, _) =>
                Center(child: title(context, 650, const Color(0xCC0000FF))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<({Rect bounds, (int, int, int) color})> painted() async {
      final pixels = await ScreenPixels.capture(tester, _screen);
      final bounds = pixels.where((r, g, b) => g < 20 && r + b > 40).bounds!;
      return (
        bounds: bounds,
        color: pixels.at(bounds.left.toInt() + 5, bounds.top.toInt() + 3),
      );
    }

    controller.expand(0);
    for (final width in [700.0, 600.0, 800.0]) {
      await pumpFrames(tester, 8);
      tester.view.physicalSize = Size(width, 600);
      await tester.pump();
      final before = await painted();
      controller.toggleMode();
      await tester.pump();
      expect(await painted(), before, reason: 'switch at $width');
      await tester.pump();
      expect(await painted(), before, reason: 'diversion at $width');
    }
    await tester.pumpAndSettle();
    expect((await painted()).bounds, const Rect.fromLTWH(0, 0, 160, 10));
    expect(controller.isTransitioning, isFalse);
  });

  testWidgets('a part of another shape flies in the lines it lands with', (
    tester,
  ) async {
    // On the thumbnail, two lines of two words in 80; on the page, one.
    final controller = TabOverviewController<int>(initialTabs: [0]);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _screen,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: TabOverview<int>.builder(
            controller: controller,
            tabThumbnailBuilder: (context, tab) => Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 80,
                child: TabHero(tag: 'words', child: words(_thumbnailTitle)),
              ),
            ),
            tabBuilder: (context, tab) => Center(
              child: TabHero(tag: 'words', child: words(_pageTitle)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    controller.expand(0);
    await tester.pumpAndSettle();

    // On each frame the thumbnail's words show on, faint or in full, they're
    // in two lines of two, never in a line of three on their way there.
    controller.collapse();
    final shown = await pumpFlight(tester, controller, () async {
      final pixels = await ScreenPixels.capture(tester, _screen);
      final faint = pixels.where((r, g, b) => r - g > 40 && r > b);
      final full = pixels.where((r, g, b) => r > 240 && g < 15 && b < 15);
      return (faint.bounds?.width, full.count > 0);
    });
    final widths = [for (final (width, _) in shown) ?width];
    expect(widths, isNotEmpty);
    expect(widths.every((width) => width <= 81), isTrue, reason: '$widths');
    expect(
      shown.where((frame) => frame.$1 != null && !frame.$2),
      isNotEmpty,
      reason: 'no frame with the words fading in',
    );
  });

  testWidgets('a part wider than the part flies scaled down to it, inside '
      'its tab', (tester) async {
    const tab = Color(0xFF008000);
    // Twelve words: on the thumbnail, six lines of two in 80; on the page, a
    // line of 480, as wide as a narrow tab can't hold.
    final controller = TabOverviewController<int>(initialTabs: [0]);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _screen,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: TabOverview<int>.builder(
            controller: controller,
            thumbnailsGridDelegate:
                const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 8,
                ),
            thumbnailDecoration: const BoxDecoration(color: tab),
            expandedTabDecoration: const BoxDecoration(color: tab),
            removeTabButtonBuilder: (context, tab) => const SizedBox.shrink(),
            tabThumbnailBuilder: (context, tab) => Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 80,
                child: TabHero(
                  tag: 'words',
                  child: words(_thumbnailTitle, count: 12),
                ),
              ),
            ),
            tabBuilder: (context, tab) => Center(
              child: TabHero(tag: 'words', child: words(_pageTitle, count: 12)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // On each frame the page's words show on, they're inside the tab.
    controller.expand(0);
    final outside = await pumpFlight(tester, controller, () async {
      final pixels = await ScreenPixels.capture(tester, _screen);
      final tabBounds = pixels
          .where((r, g, b) => g > 60 && r < 30 && b < 30)
          .bounds!;
      final page = pixels.where((r, g, b) => b > 60 && b > g).bounds;
      return page == null ||
              tabBounds.inflate(1).expandToInclude(page) == tabBounds.inflate(1)
          ? null
          : (page, tabBounds);
    });
    expect(outside.length, greaterThan(5));
    expect(outside.nonNulls, isEmpty);
  });

  testWidgets('a tab hero outside an overview shows its child', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: TabHero(tag: 'title', child: Text('Title')),
      ),
    );
    expect(find.text('Title'), findsOneWidget);
  });
}
