<h1 align="center">tab_overview: Tab switcher for Flutter</h1>

<p align="center">Like Flutter's <code>TabBarView</code>, but with every tab shown at once as a live thumbnail that zooms into its page.</p>

<p align="center">
  <a href="#installation">Get started ›</a>&emsp;<a href="https://pub.dev/packages/tab_overview/example">See the examples ›</a>
</p>

tab_overview is a Flutter package for a tab switcher: the tabs your app keeps open, such as chats, documents or forms, show as live thumbnails in a grid, and a tap zooms one into a full page. Swipe between the pages, then zoom back out to the grid with a button, or by pulling the page down with `pullToCollapse`. Drag a thumbnail to reorder the tabs, and swipe it away or tap its close button to close it. Flutter's `TabBar` switches between a row of tabs; tab_overview is for multiple tabs that people add, close and reorder as they go, as in the tab overview of Safari or the tab switcher of Chrome. Its zoom is a hero animation within the same page, from [hero_here](https://pub.dev/packages/hero_here), and its grid reorders with [animated_reorderable](https://pub.dev/packages/animated_reorderable).

## Flutter tab switcher examples

<table>
  <tr>
    <td align="center" valign="top" width="50%">
      <img src="https://github.com/igorkurilenko/tab_overview/blob/main/assets/tab_overview_tab_switcher.webp?raw=true"
        alt="Flutter tab switcher: a tap zooms a thumbnail into its page, a swipe turns to the next one, and a pull down zooms back out to the grid; + adds a tab, a drag takes it to the front, and a swipe closes it" width="220"/>
      <p><b>Tab switcher with live thumbnails</b></p>
      <p>Numbered tabs as live thumbnails in a grid: tap one, and it zooms into its page, where a swipe turns to the next tab. Pull the page down, and it zooms back out. Drag a thumbnail to reorder the tabs, swipe it away to close its tab, and tap + to add one. <a href="https://github.com/igorkurilenko/tab_overview/blob/main/example/lib/main.dart">See the code ›</a></p>
    </td>
    <td align="center" valign="top" width="50%">
      <img src="https://github.com/igorkurilenko/tab_overview/blob/main/assets/tab_overview_chats.webp?raw=true"
        alt="Flutter chats as tabs: a tapped card opens into its chat on a spring, its avatar, name and latest message flying to their places, and a pull down on the chat's bar closes it back into its card" width="220"/>
      <p><b>Chats as tabs</b></p>
      <p>A messenger's chats as cards of their own: tap one, and the chat opens on a spring, its avatar, name and latest message flying to their places on its page with <code>TabHero</code>. Pull it down by its bar, and it closes back into its card. <a href="https://github.com/igorkurilenko/tab_overview/tree/main/example/lib/chat_tabs">See the code ›</a></p>
    </td>
  </tr>
</table>

## Features

- **Overview and Expanded Modes**: Users can view all tabs in a grid format (overview mode) or expand a selected tab for a detailed view.
- **Reorderable and Removable Tabs**: Drag-and-drop reordering and tap-to-remove functionality provide a natural tab management experience.
- **Customizable Animations and Layouts**: Fine-tune animation duration and curve, or zoom on a spring, and the grid layout and decorations for thumbnails and expanded views.
- **Thumbnails of Your Own**: Show each tab as a card of your own, such as a chat's avatar, name and latest message, and fly its parts to their places on the page with `TabHero`.
- **Pull to Collapse**: Optionally, pull the expanded tab down to collapse it into its thumbnail, with `pullToCollapse: true`.

## Installation

To install `tab_overview` using the command line, you can run:

```sh
flutter pub add tab_overview
```

This command will automatically add the latest version of `tab_overview` to your `pubspec.yaml` file and download the package.

## Usage Example

Below is a comprehensive example to help you get started with `TabOverview`, demonstrating tab management with thumbnails, reordering, and removal.

```dart
import 'package:material_ui/material_ui.dart';
import 'package:tab_overview/tab_overview.dart';

void main() {
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
        home: TabOverviewExample(),
      );
}

class TabOverviewExample extends StatefulWidget {
  const TabOverviewExample({super.key});

  @override
  State<TabOverviewExample> createState() => TabOverviewExampleState();
}

class TabOverviewExampleState extends State<TabOverviewExample> {
  // Step 1: Initialize a TabOverviewController with your tab type.
  // This controller will manage the state, including switching tabs, adding, and removing.
  final controller = TabOverviewController<Tab>();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.grey.shade200,
        // Step 2: Use TabOverview.builder to create the TabOverview widget.
        // Configure the controller, padding, tab content builder, and styling for thumbnails.
        body: TabOverview<Tab>.builder(
          controller: controller, // Attach the controller
          thumbnailsGridPadding: MediaQuery.viewPaddingOf(context).copyWith(
            left: 16,
            right: 16,
          ), // Customize grid padding
          tabBuilder: (context, tab) => TabWidget(
            tab: tab,
            // Step 3: Toggle tab expansion or collapse when a thumbnail is tapped.
            onTap: () => controller.isTabExpanded(tab)
                ? controller.collapse() // Collapse if expanded
                : controller.expand(tab), // Expand on tap
          ),
          thumbnailDecoration: BoxDecoration(
            borderRadius:
                BorderRadius.circular(32), // Add rounded corners to thumbnails
          ),
          // Which tabs the user may close or move. Every tab may, by default.
          isTabRemovable: (tab) => tab.removable,
          isTabReorderable: (tab) => tab.reorderable,
        ),
        floatingActionButton: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            mainAxisSize: MainAxisSize.max,
            children: [
              // A button to toggle between overview and expanded modes.
              IconButton(
                onPressed: controller.toggleMode,
                icon: const Icon(Icons.auto_awesome_motion_outlined),
              ),
              // A button to dynamically add new tabs.
              IconButton(
                onPressed: () =>
                    controller.add(Tab(controller.tabs.length + 1)),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
      );
}

class TabWidget extends StatelessWidget {
  final Tab tab;
  final VoidCallback? onTap;

  const TabWidget({
    super.key,
    required this.tab,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          color: Colors.grey.shade300,
          child: Center(
            child: Text(
              '$tab',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 60,
                  ),
            ),
          ),
        ),
      );
}

// A Tab model. TabOverview's isTabRemovable and isTabReorderable read its
// `removable` and `reorderable`, which a tab could set to false to stay put.
class Tab {
  final int num;

  Tab(this.num);

  bool get removable => true;

  bool get reorderable => true;

  @override
  String toString() => '$num';
}
```

### Explanation of Key Components

- **TabOverviewController**: Manages the active tab, mode switching, and tab list. It's a `ChangeNotifier`, so a `ListenableBuilder` can rebuild with it.
- **Active tab**: The tab the expanded view shows, and that `toggleMode` expands: the last one expanded, swiped to in the expanded view, or set with `activeTab`, wherever its thumbnail is scrolled in the overview.
- **TabOverview.builder**: `tabBuilder` builds a page and `tabThumbnailBuilder` customizes its thumbnail. `layoutBuilder` wraps the grid and `gridForegroundBuilder` puts controls above flying thumbnails.
- **isTabRemovable & isTabReorderable**: Tell which tabs the user may close or move. Every tab may, by default.
- **dragGestureRecognizerFactory & heldThumbnailBuilder**: How a thumbnail is picked up to move it, a long press by default, and how it looks while it's held, scaled up and faded a little by default. A recognizer of your own can pick it up sooner, or only by a part of it, such as an avatar, and a builder of your own gets the animation of it being picked up and let go.
- **Expanded and Thumbnail Views**: Customize how each tab appears in both overview and expanded modes.

### One editor in a sibling bar

Give `TabPageDragSurface` the overview's controller and wrap just the free area of the bar. A drag there uses the expanded pager's own scroll position, physics and direction. Leave buttons and the text field outside it. Listen to `pageProgress` in the bar so only the bar follows every frame.

To fade the bar in as a thumbnail opens and out as the page closes, listen to `controller.pageShown`. It stays at 1 during a pull until the page starts to collapse. Use `controller.pagePull` to follow the drag and return.

Set `allowPageSwipes: false` on `TabOverview.builder` to let users turn pages only from the bar. This disables direct paging by touch, trackpad and wheel while keeping the page's own controls, scrolling, pull-to-collapse and programmatic navigation available. It defaults to `true`.

With bar-only paging and no `onTrailingSwipe`, a fast flick can cross several tabs. Touch the bar again to catch the moving page. A quick flick in the same direction adds speed; holding or reversing drops the previous momentum. The pager eases to a stop at a tab, including the first and last.

In this mode, pulling outward at either end stretches the page against increasing resistance, up to a quarter of the viewport. This works even with one tab. During the pull and return, `page` can go below zero or above the last index by the visible stretch divided by the page stride. `trailingProgress` stays zero.

`TabPageProgress.edgeDisplacement` is a `double` in viewport widths: negative before the first tab, positive past the last, in either text direction. It is zero at rest, between tabs and for a trailing destination. To shrink a sibling panel by the same proportion, use `progress.edgeDisplacement.abs() * panelWidth`. The pager already accounts for the gap between pages and edge resistance.

Here each `Document` holds a `title` and a `draft` (`TextEditingController`). There's one `TextField` in the bar. It follows the swipe but keeps editing `settledTab` until the pager lands. The host's `newTab` can add and select a document with `tabs..add(doc)..activeTab = doc`.

```dart
Widget workspace(TabOverviewController<Document> tabs, VoidCallback newTab) =>
    Column(
      children: [
        Expanded(
          child: TabOverview<Document>.builder(
            controller: tabs,
            tabBuilder: (_, doc) => GestureDetector(
              onTap: () => tabs.expand(doc),
              child: Center(child: Text(doc.title)),
            ),
            onTrailingSwipe: newTab,
            trailingPageBuilder: (_) => const Center(child: Text('New tab')),
          ),
        ),
        ValueListenableBuilder<TabPageProgress<Document>?>(
          valueListenable: tabs.pageProgress,
          builder: (context, p, _) {
            if (p == null) return const SizedBox(height: 48);
            final rtl = Directionality.of(context) == TextDirection.rtl;
            final dx = p.settledIndex - p.page;
            return Row(
              children: [
                Expanded(
                  child: ClipRect(
                    child: FractionalTranslation(
                      translation: Offset(rtl ? -dx : dx, 0),
                      child: TextField(controller: p.settledTab.draft),
                    ),
                  ),
                ),
                TabPageDragSurface<Document>(
                  controller: tabs,
                  child: SizedBox(
                    width: 80,
                    height: 48,
                    child: Opacity(
                      opacity: p.trailingProgress,
                      child: const Icon(Icons.add),
                    ),
                  ),
                ),
                IconButton(onPressed: tabs.collapse, icon: const Icon(Icons.grid_view)),
              ],
            );
          },
        ),
      ],
    );
```

- `pageProgress` is a `ValueListenable<TabPageProgress<T>?>`. Its value is null on the grid, without an active tab, or with no expanded pager attached. Ordinary drags notify synchronously. Changes during build, layout or paint (including attachment and detachment) notify once after the frame, with the latest value. The controller owns the listenable; dispose the controller when done.
- `page` increases in tab order, from zero (swipe left in LTR, right in RTL). `isScrolling` covers dragging, snapping back or forward, and animated `scrollToTab` or `expand` while expanded. `activeTab` can change mid-swipe; `settledTab` and `settledIndex` stay put until rest. A pointer cancel returns to the settled tab and sets `isCanceled` through that stop. Simply reversing or falling short settles normally.
- Setting `activeTab` jumps to a settled selection. Inserting, removing or reordering normally interrupts paging and follows the active tab at its new index. During a pointer-canceled return, if the origin survives, the pager returns to that tab even if another tab was active at the midpoint. Removing the expanded tab still collapses it. A new controller starts at its own selection.
- Only `onTrailingSwipe` enables the extra destination, even with just one tab. `trailingPageBuilder` is optional. `trailingProgress` runs from 0 to 1; `page` can reach `tabs.tabs.length`, so don't use it directly as an index. Use the callback for the action, **not** a progress threshold: reaching 1 while holding can still be reversed. It fires once on landing after a swipe. If the host doesn't change the pages, they turn back to the last real tab.

## API Overview

### Classes

- **TabOverview**: The widget that shows the tabs, as a grid of thumbnails or as the expanded tab's page.
- **TabOverviewController**: Holds the tabs, the active tab and the mode, and animates the changes:
  - `add` adds a tab after the others and `insert` adds one at an index, and `remove` and `removeAt` remove one. `add`, `insert` and `remove` return whether they changed anything. Each takes an optional `duration` and `curve`, which override the controller's `addRemoveTransition`.
  - `scrollToTab` and `scrollToTabAt` scroll to a tab, over the controller's `scrollTransition` unless a call says otherwise.
  - `expand`, `expandAt`, `collapse` and `toggleMode` switch the mode. Each takes an optional `duration` and `curve`, which override the controller's `transition`.
  - `activeTab` is the tab the expanded view shows, and `activeIndex` is its index, or `null`.
  - `isTransitioning` tells whether a tab is flying between its thumbnail and its page.
  - `pageShown` is a `ValueListenable<double>` owned by the controller. It follows the zoom, including reversals, clamped between 0 on the grid and 1 on the pages. When two tabs fly at once, it follows the more visible page.
  - It's a `ChangeNotifier`, and also has typed listeners for each kind of change.
- **TabTransition**: How long an animation takes, and how it eases. The controller's `transition` sets it for expanding and collapsing, its `addRemoveTransition` for adding and removing tabs, and its `scrollTransition` for scrolling to a tab. The widget's `thumbnailsMotion` sets it for thumbnails moving in the grid. `TabTransition.spring` makes one that tabs expand and collapse on as on a spring.
- **TabHero**: A part of a tab, such as its title, that flies on its own between the tab's thumbnail and its page.
- **FittedTab**: Shows a tab's content scaled down to fit a thumbnail, as the default thumbnail does.
- **RemoveTabButton**: The default remove button. Use it in a `removeTabButtonBuilder` to keep its look and do something else when it's pressed.

### Errors

A controller method that takes a tab throws an `ArgumentError` for a tab that isn't in the overview. `remove` is the exception: it returns `false`, as `add` and `insert` do for a tab that's already there. A method that takes an index throws a `RangeError` for an index out of range.

### Enums

- **TabOverviewMode**: Specifies display mode (`overview` or `expanded`).

### Typedefs

- **ModelWidgetBuilder**: Builds a widget for a tab, as `tabBuilder` and the other builders do.
- **TabAddedListener**: Callback triggered when a tab is added.
- **TabRemovedListener**: Callback triggered when a tab is removed.
- **ModeChangedListener**: Callback triggered when the display mode changes.
- **ActiveTabChangedListener**: Callback triggered when the active tab changes.
- **TabsReorderedListener**: Callback triggered when tabs are reordered.

### Migrating from 0.1

0.2.0 removes what 0.1.20 and 0.1.21 deprecated, and changes a few names. The [changelog](CHANGELOG.md) has a table of each change and what to use instead.

## Customization

### Responsive Thumbnail Grid Layout

The `TabOverview` widget automatically adjusts the grid layout for thumbnails based on the screen size:

- **Large screens**: Displays thumbnails in a 4-column grid.
- **Medium screens**: Displays thumbnails in a 3-column grid.
- **Small screens**: Displays thumbnails in a 2-column grid with a different aspect ratio for a compact view.

You can also override this default layout by providing a custom `thumbnailsGridDelegate` to control the grid configuration manually.

Use `layoutBuilder` to wrap the live thumbnail grid. Include `grid` once. The
whole layout zooms and fades with the thumbnails when a tab opens, closes
or is pulled. The bars stay put while the cells scroll.

```dart
TabOverview<Document>.builder(
  controller: tabs,
  tabBuilder: (_, document) => DocumentPage(document),
  layoutBuilder: (context, grid) => Scaffold(
    appBar: AppBar(title: const Text('Documents')),
    body: grid,
    bottomNavigationBar: const DocumentActions(),
  ),
)
```

The bars in `layoutBuilder` sit below flying thumbnails. Use
`gridForegroundBuilder` for controls that should appear above them and their
`TabHero`s. For example, position bars at the top and bottom of a `Stack`,
leaving the space between them open to taps and drags on the grid.

Both layers stay mounted, zoom and fade with the grid, and accept input only
when the grid has settled. The foreground also fades out as the page appears
and stays hidden while the page is pulled.

Use `trailingThumbnailCount` and `trailingThumbnailBuilder` for extra cells after the tabs, starting in any free space in the last row. They share the grid's scrolling and padding, even with no tabs. The builder's index starts at zero among the extra cells. These widgets handle their own taps and have no page, close button or reorder gesture.

```dart
TabOverview<Document>.builder(
  controller: tabs,
  tabBuilder: (_, document) => DocumentPage(document),
  trailingThumbnailCount: suggestions.length,
  trailingThumbnailBuilder: (_, index) => SuggestionCard(suggestions[index]),
)
```

### Decorations

Style your tabs with the following properties:
- **thumbnailDecoration**: Apply decoration to each thumbnail in overview mode.
- **expandedTabDecoration**: Apply decoration to the expanded view of a tab.
- **tabDecorationBuilder**: Build each tab's decoration from where it is on its way, how high it's lifted and which way it heads, such as with a shadow of your own. `TabDecorations.lifted` and `TabDecorations.flat` are ready-made.

As a tab zooms, its decoration turns from the one into the other, and, by default, it casts a soft shadow in its decoration's shape, which grows as it leaves its place and fades as it lands, so it reads apart from the grid it flies over. A page pulled down with `pullToCollapse` casts one too.

### Transitions

A tab expands and collapses over 300 ms along `Curves.easeInOut`. To change that everywhere, give the controller a `transition`:

```dart
final controller = TabOverviewController<Tab>(
  transition: const TabTransition(duration: Duration(milliseconds: 450)),
);
```

A call can still pass its own `duration` and `curve`, as in `controller.expand(tab, duration: ...)`. Thumbnails moving to new places in the grid follow the widget's `thumbnailsMotion`.

To expand and collapse tabs on a spring, give the controller a `TabTransition.spring`. A tab then flies from where it is at the speed it has, so a page let go of mid-pull collapses as fast as it was pulled, and a spring with some bounce carries it a little past its page's size, or its thumbnail's, and back:

```dart
final controller = TabOverviewController<Tab>(
  transition: TabTransition.spring(
    SpringDescription.withDurationAndBounce(
      duration: const Duration(milliseconds: 350),
      bounce: .15,
    ),
  ),
);
```

Tabs added and removed scale and fade in and out over 350 ms, linearly, and scrolling to a tab takes 350 ms along `Curves.easeInOut`. The controller's `addRemoveTransition` and `scrollTransition` change those everywhere, and a call to `add`, `remove`, `removeAt`, `scrollToTab` or `scrollToTabAt` can pass its own:

```dart
final controller = TabOverviewController<Tab>(
  addRemoveTransition: const TabTransition(
    duration: Duration(milliseconds: 250),
    curve: Curves.easeOut,
  ),
  scrollTransition: const TabTransition(duration: Duration(milliseconds: 500)),
);
```

A tab swiped away doesn't scale or fade, whatever `addRemoveTransition` says: it flies off as it is when let go, at the speed it's let go at, speeding up evenly if it would otherwise take more than a quarter of a second to get out of sight.

### Thumbnails of Your Own

With `tabThumbnailBuilder`, a tab's thumbnail can be a card of its own rather than its page scaled down, such as a chat's avatar, name and latest message. As the tab zooms in, its card fades into its page, and back as it zooms out. Wrap a part that's on both, such as the chat's name, in a `TabHero` with the same tag on each, and it flies on its own from its place on the card to its place on the page:

```dart
TabOverview<Chat>.builder(
  controller: controller,
  tabThumbnailBuilder: (context, chat) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      TabHero(tag: 'avatar', child: Avatar(chat.name, size: 64)),
      TabHero(tag: 'name', child: Text(chat.name)),
      TabHero(tag: 'last message', child: Text(chat.lastMessage)),
    ],
  ),
  // ChatPage shows the avatar and the name in its bar, and the last
  // message at its bottom, each in a TabHero with the same tag.
  tabBuilder: (context, chat) => ChatPage(chat),
)
```

A part that's a scaled copy of the other, such as a name set bigger, grows or shrinks as it flies, and a message wrapped to another width fades from the one into the other, each keeping its own lines, so no word jumps from line to line. The [chats example](https://github.com/igorkurilenko/tab_overview/tree/main/example/lib/chat_tabs) shows chats as cards that open into their pages this way.

Set `keepTextSize: true` on both `TabHero`s to crossfade text at its original size and leading edge. If a control appears on only one side, use `TabHero.placeholder` with the matching tag and a size on the other side.

Use `thumbnailSurfaceRect` to describe the picture within a custom thumbnail. The page surface then zooms into just that rectangle, leaving a caption outside it. `pageSurfaceOutset` extends the painted surface beyond the page without moving its content.

### Heroes shared with a sibling

To fly a `HeroHere` between a tab's page and a sibling, put one `HeroHereSwitcher` around both. Give the two heroes the same tag and different keys. On `TabOverview.builder`, use `flies: (tag) => tag is! DocumentTag` to leave `DocumentTag` heroes to the outer switcher. Change the outer switcher's `switchKey` when the hero changes places. By default the overview handles all tags. Tabs, close buttons and `TabHero` parts always fly inside the overview.

### Pull to Collapse

With `pullToCollapse: true`, the expanded tab can be pulled down to collapse it, as in hero_here's show details example. It's pulled by a drag on a part of it outside its scroll views, such as an app bar above a list, or anywhere on a tab without one. A drag that starts in a vertical scroll view never pulls the tab, whatever the pointer: it scrolls the view, unless the view doesn't scroll with that pointer, as a list doesn't with a mouse by default. So a list never pulls its tab, whether it's at its top or, as a chat's list is, at its bottom. As it's pulled, the tab shrinks and its corners round toward `thumbnailDecoration`'s. Let go once it's pulled 50 pixels, or while it moves down fast, and it collapses into its thumbnail from where it is, at the speed it had. Otherwise it goes back.

It's off by default. `topBarBuilder` builds a fixed header over each page. A page header moves with its page during a pull. A sibling can follow the downward drag and return with `controller.pagePull`.

By default, `topBarBuilder` also gets a null tab to build a fixed header over the grid, below flying thumbnails. With `gridForegroundBuilder`, `topBarBuilder` builds only page headers.

For custom motion, `pullGeometry` receives the signed drag in logical pixels (positive down, negative for a lift) and the page height. Return the page's scale and vertical offset. The default behavior needs no callback.

## License

This package is licensed under the Apache License, Version 2.0. See [LICENSE](https://www.apache.org/licenses/LICENSE-2.0) for details.
