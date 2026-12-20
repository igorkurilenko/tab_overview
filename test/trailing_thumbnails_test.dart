import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tab_overview/tab_overview.dart';

Widget grid(
  TabOverviewController<int> tabs,
  int count, {
  ValueChanged<int>? onTap,
  String label = 'Extra',
}) => MaterialApp(
  home: Material(
    child: TabOverview<int>.builder(
      controller: tabs,
      thumbnailsGridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisExtent: 120,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      thumbnailsGridPadding: const EdgeInsets.fromLTRB(10, 10, 10, 80),
      tabBuilder: (_, tab) => Center(child: Text('Page $tab')),
      tabThumbnailBuilder: (_, tab) => Center(child: Text('Tab $tab')),
      trailingThumbnailCount: count,
      trailingThumbnailBuilder: count == 0
          ? null
          : (_, index) {
              RangeError.checkValueInInterval(index, 0, count - 1);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap?.call(index),
                child: Center(child: Text('$label $index')),
              );
            },
    ),
  ),
);

Future<void> move(WidgetTester tester, String from, String to) async {
  final drag = await tester.startGesture(tester.getCenter(find.text(from)));
  await tester.pump(const Duration(milliseconds: 600));
  await drag.moveTo(tester.getCenter(find.text(to)));
  await tester.pump(const Duration(milliseconds: 50));
  await drag.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('extra cells work alone and handle their own taps', (
    tester,
  ) async {
    final tabs = TabOverviewController<int>();
    final tapped = <int>[];
    await tester.pumpWidget(grid(tabs, 2, onTap: tapped.add));
    expect(find.byType(RemoveTabButton), findsNothing);
    await tester.tap(find.text('Extra 1'));
    await tester.drag(find.text('Extra 1'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tapped, [1]);
    expect(tabs.tabs, isEmpty);
    expect(tabs.activeIndex, isNull);
    expect(tabs.pageProgress.value, isNull);
    expect(tabs.overview, isTrue);
    expect(find.byType(PageView), findsNothing);
    expect(find.text('Extra 1'), findsOneWidget);
  });

  testWidgets('extra cells fill the row but never become pages', (
    tester,
  ) async {
    final tabs = TabOverviewController<int>(initialTabs: [1, 2]);
    await tester.pumpWidget(grid(tabs, 2));
    final tab = tester.getCenter(find.text('Tab 2'));
    final extra = tester.getCenter(find.text('Extra 0'));
    expect(extra.dy, tab.dy);
    expect(extra.dx, greaterThan(tab.dx));
    expect(tester.getCenter(find.text('Extra 1')).dy, tab.dy + 130);
    expect(find.byType(RemoveTabButton), findsNWidgets(2));
    await tester.tap(find.text('Extra 0'));
    expect(tabs.overview, isTrue);
    expect(tabs.activeTab, 1);
    tabs.expand(1);
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.fling(find.byType(PageView), const Offset(-650, 0), 1400);
      await tester.pumpAndSettle();
      expect(tabs.activeIndex, 1);
      expect(tabs.pageProgress.value!.settledTab, 2);
      expect(tabs.pageProgress.value!.trailingProgress, 0);
      expect(find.text('Page 2').hitTestable(), findsOneWidget);
    }
    await tester.pumpWidget(grid(tabs, 0));
    await tester.pumpAndSettle();
    expect(tabs.activeTab, 2);
    tabs.collapse();
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Tab 2')), tab);
    expect(find.text('Extra 0'), findsNothing);
  });

  testWidgets('a pending cell can become a tab as the tail changes', (
    tester,
  ) async {
    final tabs = TabOverviewController<int>();
    await tester.pumpWidget(grid(tabs, 0));
    await tester.pumpWidget(grid(tabs, 2));
    final first = tester.getCenter(find.text('Extra 0'));
    final second = tester.getCenter(find.text('Extra 1'));
    tabs.add(7);
    await tester.pumpWidget(grid(tabs, 1, label: 'Remaining'));
    await tester.pumpAndSettle();
    expect(tabs.tabs, [7]);
    expect(tabs.activeTab, 7);
    expect(tester.getCenter(find.text('Tab 7')), first);
    expect(tester.getCenter(find.text('Remaining 0')), second);
    tabs.insert(0, 6);
    await tester.pumpAndSettle();
    expect(tabs.activeIndex, 1);
    expect(tester.getCenter(find.text('Tab 7')), second);
    expect(find.text('Remaining 0'), findsOneWidget);
    tabs.remove(6);
    tabs.remove(7);
    await tester.pumpAndSettle();
    expect(tabs.activeIndex, isNull);
    expect(tester.getCenter(find.text('Remaining 0')), first);
    await tester.pumpWidget(grid(tabs, 0));
    await tester.pumpWidget(grid(tabs, 2));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Extra 1')), second);
  });

  testWidgets('a single lazy grid keeps its bottom inset as its tail changes', (
    tester,
  ) async {
    final tabs = TabOverviewController<int>(initialTabs: [1]);
    await tester.pumpWidget(grid(tabs, 29));
    expect(find.text('Extra 28'), findsNothing);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    final extent = position.maxScrollExtent;
    await tester.pumpWidget(grid(tabs, 32));
    await tester.pumpAndSettle();
    expect(position.maxScrollExtent, extent + 130);
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('Extra 31').hitTestable(), findsOneWidget);
    expect(
      tester.getCenter(find.text('Extra 31')).dy,
      position.viewportDimension - 80 - 60,
    );
    await tester.pumpWidget(grid(tabs, 1));
    await tester.pumpAndSettle();
    expect(position.pixels, 0);
    expect(find.text('Tab 1').hitTestable(), findsOneWidget);
    expect(find.text('Extra 0').hitTestable(), findsOneWidget);
  });

  testWidgets('switching controllers also moves the start of the extra cells', (
    tester,
  ) async {
    final first = TabOverviewController<int>(initialTabs: [1, 2]);
    final second = TabOverviewController<int>();
    await tester.pumpWidget(grid(first, 1));
    await tester.pumpWidget(grid(second, 1));
    await tester.pumpAndSettle();
    expect(find.text('Tab 1'), findsNothing);
    expect(find.text('Extra 0'), findsOneWidget);
    second.add(3);
    await tester.pumpAndSettle();
    expect(find.text('Tab 3'), findsOneWidget);
    expect(find.text('Extra 0'), findsOneWidget);
  });

  testWidgets('reordering tabs cannot pick up or displace extra cells', (
    tester,
  ) async {
    final tabs = TabOverviewController<int>(initialTabs: [1, 2]);
    await tester.pumpWidget(grid(tabs, 2));
    final extra = tester.getCenter(find.text('Extra 0'));
    await move(tester, 'Extra 0', 'Tab 1');
    await move(tester, 'Tab 2', 'Extra 0');
    expect(tabs.tabs, [1, 2]);
    await move(tester, 'Tab 2', 'Tab 1');
    expect(tabs.tabs, [2, 1]);
    expect(tabs.activeIndex, 1);
    expect(tester.getCenter(find.text('Extra 0')), extra);
  });
}
