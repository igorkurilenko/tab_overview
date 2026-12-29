// Copyright 2024 Igor Kurilenko
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

part of '../tab_overview.dart';

/// The same zoom and input gate on either side of the switcher's sky.
class _GridLayer<T> extends StatelessWidget {
  const _GridLayer({
    required this.overview,
    required this.child,
    this.foreground = false,
  });

  final TabOverview<T> overview;
  final Widget child;
  final bool foreground;

  TabOverviewController<T> get controller => overview.controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller._flights.changed,
    builder: (context, layer) {
      // A pull can expose the grid before it owns input again.
      final inactive = controller.expanded || controller.isTransitioning;
      return ExcludeFocus(
        excluding: inactive,
        child: ExcludeSemantics(
          excluding: inactive,
          child: IgnorePointer(
            ignoring: inactive,
            child: foreground
                ? FadeTransition(
                    opacity: _Eased(
                      Animation<double>.fromValueListenable(
                        controller.pageShown,
                      ),
                      _kPageFadeIn,
                      fadesOut: true,
                    ),
                    child: layer,
                  )
                : layer,
          ),
        ),
      );
    },
    child: ScrollConfiguration(
      behavior: overview.scrollBehavior ?? ScrollConfiguration.of(context),
      // A swipe changes the active tab, whose page may be pulled.
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, items) {
          final tab = controller.activeTab;
          final entry = tab == null ? null : controller._model.entryOf(tab);
          return ListenableBuilder(
            listenable: entry?.pull ?? kAlwaysDismissedAnimation,
            builder: (context, items) => _buildZoom(context, entry, items!),
            child: items,
          );
        },
        child: child,
      ),
    ),
  );

  // A pull brings the grid back at once; a collapse carries on from there.
  Widget _buildZoom(BuildContext context, _TabEntry<T>? entry, Widget items) {
    final distance = entry?.pull.value ?? 0;
    final pulled = _pullProgress(distance);
    final followsPull = controller.expanded && pulled > 0;
    final transition = followsPull
        ? controller.transition
        : controller._flights.of(controller.activeTab)?.transition ??
              controller.transition;
    final duration = followsPull ? Duration.zero : transition.duration;
    // Opacity can finish at the commit threshold. Scale follows the actual
    // shrink instead, leaving the neighbors room to zoom in on release.
    final geometry = followsPull
        ? overview.pullGeometry?.call(
            distance,
            (TabContentSize.maybeOf(context) ?? MediaQuery.sizeOf(context))
                .height,
          )
        : null;
    final shrink = geometry == null
        ? pulled
        : clampDouble(1 - geometry.scale, 0, 1);
    return AnimatedScale(
      scale: controller.expanded
          ? lerpDouble(_kThumbsGridScaleWhenExpanded, 1, shrink)!
          : 1,
      duration: duration,
      curve: transition.curve,
      child: AnimatedOpacity(
        opacity: controller.expanded
            ? lerpDouble(_kThumbsGridOpacityWhenExpanded, 1, pulled)!
            : 1,
        duration: duration,
        curve: controller.expanded
            ? Curves.fastOutSlowIn.flipped
            : Curves.fastOutSlowIn,
        child: items,
      ),
    );
  }
}

class _TabThumbnailsGrid<T> extends StatefulWidget {
  final TabOverview<T> overview;

  /// The overview's [TabOverview.thumbnailsGridDelegate], or the default
  /// one for the overview's size.
  final SliverGridDelegate gridDelegate;

  const _TabThumbnailsGrid({
    super.key,
    required this.overview,
    required this.gridDelegate,
  });

  @override
  State<_TabThumbnailsGrid<T>> createState() => _TabThumbnailsGridState<T>();
}

class _TabThumbnailsGridState<T> extends State<_TabThumbnailsGrid<T>>
    with _TabHeroes<T>
    implements _ThumbnailsView<T> {
  var thumbsGridKey = GlobalKey<AnimatedReorderableState>();
  final scrollController = ScrollController();

  _TabOverviewModel<T> get model => controller._model;

  // Whether the tab's thumb is built, so has a hero for a flight to fly to
  // or from. A thumb that isn't needs a stand-in.
  @override
  bool thumbBuilt(T tab) =>
      thumbsGridState!.isItemRendered(model.indexOfTab(tab));

  // Whether most of the tab's thumb, its middle, is in the grid's viewport,
  // as last laid out, so a flight to it lands in view. The grid builds
  // thumbs a little past the viewport's edges too, so a thumb may be built,
  // with a hero to fly to, and still be out of view.
  @override
  bool thumbInView(T tab) {
    final index = model.indexOfTab(tab);
    final grid = _renderGrid;
    if (index == -1 || grid == null || grid.geometry == null) return false;
    final geometry = grid.gridDelegate
        .getLayout(grid.constraints)
        .getGeometryForChildIndex(index);
    final middle =
        grid.constraints.precedingScrollExtent +
        geometry.scrollOffset +
        geometry.mainAxisExtent / 2;
    final position = scrollController.position;
    return middle >= position.pixels &&
        middle <= position.pixels + position.viewportDimension;
  }

  @override
  TabOverview<T> get overview => widget.overview;

  @override
  TabOverviewController<T> get controller => overview.controller;

  AnimatedReorderableState? get thumbsGridState => thumbsGridKey.currentState;

  // The scroll offset of the thumb at [index] in the grid as last laid out,
  // up to how far the grid scrolls.
  @override
  double getThumbScrollOffset(int index) {
    final grid = _renderGrid;
    // A sliver has no geometry until it's laid out.
    if (grid == null || grid.geometry == null) return 0;
    final offset = grid.gridDelegate
        .getLayout(grid.constraints)
        .getGeometryForChildIndex(index)
        .scrollOffset;
    return min(scrollController.position.maxScrollExtent, offset);
  }

  // The grid's sliver.
  RenderSliverGrid? get _renderGrid =>
      _sliverScrolledBy<RenderSliverGrid>(scrollController);

  // The grid's items. A mode change or a flight rebuilds the rest of the
  // grid, not them: a cell listens to what changes it. Built anew when the
  // overview, or the delegate for its size, does.
  Widget? _items;

  // Each tab's cell, by its entry. The grid gets the same widget each time
  // it builds a tab, so a tab that only moves to another index, as the tabs
  // after a removed one do, and those a dragged tab passes, doesn't build
  // again. Nor does a resize, which brings a new delegate. Built anew when
  // the overview is, as what a cell builds may change with it.
  var _cells = Expando<Widget>();

  @override
  void initState() {
    super.initState();
    controller._attachThumbnails(this);
  }

  @override
  void didUpdateWidget(_TabThumbnailsGrid<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldController = oldWidget.overview.controller;
    final oldTrailingCount = oldWidget.overview.trailingThumbnailCount;
    if (controller != oldController) {
      oldController._detachThumbnails(this);
      controller._attachThumbnails(this);
      if (oldTrailingCount != 0 || overview.trailingThumbnailCount != 0) {
        // A new controller can put the boundary between tabs and extra
        // cells anywhere. Build its own registry of item keys.
        thumbsGridKey = GlobalKey<AnimatedReorderableState>();
      }
    } else if (oldTrailingCount != overview.trailingThumbnailCount) {
      _resizeTrailingCells(oldTrailingCount);
    }
    if (widget.overview != oldWidget.overview) _cells = Expando();
    if (widget.overview != oldWidget.overview ||
        widget.gridDelegate != oldWidget.gridDelegate) {
      _items = null;
    }
  }

  // AnimatedReorderable reads the grid's item count only on first build.
  // Tab changes already shift the extra cells; only grow or trim the tail.
  void _resizeTrailingCells(int oldCount) {
    final grid = thumbsGridState!;
    final newCount = overview.trailingThumbnailCount;
    for (var index = oldCount; index < newCount; index++) {
      grid.insertItem(model.tabCount + index, duration: Duration.zero);
    }
    for (var index = oldCount - 1; index >= newCount; index--) {
      grid.removeItem(
        model.tabCount + index,
        (_, _) => const SizedBox.shrink(),
        duration: Duration.zero,
      );
    }
    _relayoutGrid();
  }

  // A hot reload may change what a cell builds, with the same overview.
  @override
  void reassemble() {
    super.reassemble();
    _items = null;
    _cells = Expando();
  }

  @override
  void dispose() {
    controller._detachThumbnails(this);
    scrollController.dispose();
    super.dispose();
  }

  // A relayout while expanded, such as a window resize, can move the active
  // thumb off screen. Collapse would then fly the tab off screen too. A
  // resize, the keyboard or a change of safe area changes the grid's
  // viewport or extent, which the grid's Scrollable tells after the frame.
  bool _handleScrollMetricsChanged(ScrollMetricsNotification notification) {
    if (notification.depth == 0) _revealActiveThumb();
    return false;
  }

  void _revealActiveThumb() {
    final tab = controller.activeTab;
    if (!controller.expanded || tab == null) return;
    if (controller._flights.of(tab) != null) return;
    if (!thumbInView(tab)) _jumpToThumbNow(tab);
  }

  // Jumps to the tab's thumb now, and once more after the next layout. A
  // tab added or removed in the same frame moves the thumb, and changes the
  // grid's scroll extent only at that layout.
  @override
  void jumpToThumb(T tab) {
    _jumpToThumbNow(tab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jumpToThumbNow(tab);
    });
  }

  // A tab no longer in the overview has no thumb, such as the expanded tab,
  // removed, until its collapse starts.
  void _jumpToThumbNow(T tab) {
    final index = model.indexOfTab(tab);
    if (index != -1) scrollController.jumpTo(getThumbScrollOffset(index));
  }

  @override
  void animateTo(
    double offset, {
    required Duration duration,
    required Curve curve,
  }) {
    scrollController.animateTo(offset, duration: duration, curve: curve);
  }

  // The tab's thumb enters through _buildItemPresence.
  @override
  void addTab(_TabEntry<T> entry, {required Duration duration}) {
    thumbsGridState!.insertItem(model.indexOfEntry(entry), duration: duration);
    _relayoutGrid();
  }

  // A tab swiped away skips the builder: animated_reorderable flies its
  // thumb off as it is.
  @override
  void removeTab(int index, _TabEntry<T> removed, TabTransition transition) {
    removed.beginRemoval(transition.curve, overview.removalScale);
    thumbsGridState!.removeItem(
      index,
      (context, animation) => _buildThumb(removed, removal: animation),
      duration: transition.duration,
    );
    _relayoutGrid();
  }

  // A tab added or removed off screen changes no child on screen, so the
  // grid's sliver would skip its next layout and keep the scroll extent it
  // had, a row short or long, and scrolling to a tab on a new last row would
  // stop short of it.
  void _relayoutGrid() => _renderGrid?.markNeedsLayout();

  @override
  Widget build(BuildContext context) {
    final grid = _items ??= _buildItems();
    return Stack(
      children: [
        _GridLayer<T>(
          overview: overview,
          child: overview.layoutBuilder?.call(context, grid) ?? grid,
        ),
        // Needed to support hero transition
        // if the thumb is off-screen and not rendered.
        ListenableBuilder(
          listenable: model.standInsChanged,
          builder: (context, _) => _buildOffScreenThumbs(),
        ),
      ],
    );
  }

  bool _canRemove(int index) =>
      index < model.tabCount && overview._isRemovable(model[index]);

  bool _canReorder(int index) =>
      index < model.tabCount && overview._isReorderable(model[index]);

  Widget _buildItems() => NotificationListener<ScrollMetricsNotification>(
    onNotification: _handleScrollMetricsChanged,
    child: AnimatedReorderable.grid(
      key: thumbsGridKey,
      keyGetter: (index) => index < model.tabCount
          ? model.keyAt(index)
          : ValueKey(index - model.tabCount),
      motion: MotionOptions(
        duration: overview.thumbnailsMotion.duration,
        curve: overview.thumbnailsMotion.curve,
      ),
      reorder: ReorderOptions(
        onReorder: controller._reorderTabs,
        draggableGetter: (index) => _canRemove(index) || _canReorder(index),
        reorderableGetter: _canReorder,
        gestureRecognizerFactory: overview.dragGestureRecognizerFactory,
        decoration: overview.heldThumbnailBuilder == null
            ? const ItemDecoration()
            : ItemDecoration(decorator: _buildItemHold),
      ),
      swipeToRemove: SwipeToRemoveOptions(
        onSwipeToRemove: controller.removeAt,
        directionGetter: (index) =>
            _canRemove(index) ? AxisDirection.left : null,
      ),
      insertTransition: _buildItemPresence,
      gridView: GridView.builder(
        clipBehavior: Clip.none,
        controller: scrollController,
        padding: overview.thumbnailsGridPadding,
        gridDelegate: widget.gridDelegate,
        itemCount: model.tabCount + overview.trailingThumbnailCount,
        itemBuilder: (context, index) => index < model.tabCount
            ? _cellOf(model.entryAt(index))
            : overview.trailingThumbnailBuilder!(
                context,
                index - model.tabCount,
              ),
      ),
    ),
  );

  // Every item, a tab's thumb, enters through it: an added tab's with its
  // add animation, and every other's with a completed one. The thumb picks
  // the animation up, as it knows its tab, and the index is left alone.
  Widget _buildItemPresence(
    Widget child,
    int index,
    Animation<double> animation,
  ) => _ItemPresence(
    animation: animation,
    endsAt: AnimationStatus.completed,
    child: child,
  );

  // A held item's decoration, with heldThumbnailBuilder, which only hands
  // its animation down to the thumb. The thumb builds itself with it, as it
  // knows its tab, and the index is left alone: a held tab that's removed
  // keeps the one it had.
  Widget _buildItemHold(Widget child, int index, Animation<double> animation) =>
      _ItemHold(animation: animation, child: child);

  Widget _cellOf(_TabEntry<T> entry) => _cells[entry] ??= _buildThumb(entry);

  // A removed tab's cell is the same widget as a live tab's, given its
  // [removal] animation rather than wrapped in another widget, so what it
  // shows keeps its State as it goes.
  Widget _buildThumb(_TabEntry<T> entry, {Animation<double>? removal}) =>
      _TabCellBuilder<T>(
        controller: controller,
        entry: entry,
        builder: (context) {
          // The thumb's add or remove animation, while it runs, which the
          // tab's page and stand-in scale and fade with too.
          final presence = _ItemPresence.maybeOf(context);
          final (animation, endsAt) = removal != null
              ? (removal, AnimationStatus.dismissed)
              : (presence?.animation, presence?.endsAt);
          if (animation != null && endsAt != null) {
            entry.trackPresence(animation, endsAt: endsAt);
          }
          return _buildThumbOrEmptyCell(
            context,
            entry,
            animation ?? kAlwaysCompleteAnimation,
          );
        },
      );

  Widget _buildThumbOrEmptyCell(
    BuildContext context,
    _TabEntry<T> entry,
    Animation<double> presence,
  ) {
    final tab = entry.tab;
    // The tab shows on its page, or its stand-in shows for it.
    if (controller.isTabExpanded(tab) || entry.hasStandIn) {
      return const SizedBox.shrink();
    }

    final thumb = _buildThumbnail(context, entry, presence);
    final removeButton = _TabPresence(
      animation: presence,
      entry: entry,
      child: overview._buildRemoveTabButton(context, tab),
    );

    final cell = Stack(
      children: [
        Positioned.fill(
          child: _LaidOutSize(
            onLayout: (size) => entry.thumbnailSize = size,
            child: tabHero(entry, side: _TabSide.thumbnail, child: thumb),
          ),
        ),
        if (overview._isRemovable(tab))
          removeButtonHero(
            entry,
            side: _TabSide.thumbnail,
            child: removeButton,
          ),
      ],
    );
    final buildHeld = overview.heldThumbnailBuilder;
    if (buildHeld == null) return cell;
    // At rest too, so the widgets around the thumb stay the same as it's
    // held and let go.
    return buildHeld(
      context,
      tab,
      cell,
      _ItemHold.maybeOf(context)?.animation ?? kAlwaysDismissedAnimation,
    );
  }

  // The overview's own size, not the screen's, so the stand-ins sit at its
  // top and bottom centre wherever it is placed.
  Widget _buildOffScreenThumbs() => LayoutBuilder(
    builder: (context, constraints) =>
        _buildOffScreenThumbsIn(constraints.biggest),
  );

  Widget _buildOffScreenThumbsIn(Size overviewSize) {
    return Stack(
      children: [
        for (final entry in model.standIns)
          Positioned(
            top: _isAbove(model.indexOfEntry(entry)) ? 0 : overviewSize.height,
            left: overviewSize.width / 2,
            child: SizedBox.fromSize(
              size: Size.zero,
              child: _buildOffScreenThumb(context, entry),
            ),
          ),
      ],
    );
  }

  // Whether the thumbnail at [index] is above the grid's viewport, rather
  // than below it, or nowhere, as a removed tab's.
  bool _isAbove(int index) =>
      index != -1 &&
      getThumbScrollOffset(index) < scrollController.position.pixels;

  Widget _buildOffScreenThumb(BuildContext context, _TabEntry<T> entry) {
    final tab = entry.tab;
    final thumb = _buildThumbnail(
      context,
      entry,
      entry.presence ?? kAlwaysCompleteAnimation,
    );

    return _TabCellBuilder<T>(
      controller: controller,
      entry: entry,
      // The stand-in's hero goes away as its tab expands, so the tab flies
      // from it, and comes back as the tab collapses, so the tab flies to it.
      builder: (context) => controller.isTabExpanded(tab)
          ? const SizedBox.shrink()
          : tabHero(entry, side: _TabSide.thumbnail, child: thumb),
    );
  }

  // What tabThumbnailBuilder builds, decorated, and scaled and faded in and
  // out as the tab is added and removed.
  Widget _buildThumbnail(
    BuildContext context,
    _TabEntry<T> entry,
    Animation<double> presence,
  ) => _TabPresence(
    animation: presence,
    entry: entry,
    child: _TabDecoration<T>(
      overview: overview,
      entry: entry,
      onPage: false,
      child: placeTab(
        entry,
        side: _TabSide.thumbnail,
        child: overview._buildTabThumbnail(context, entry.tab),
      ),
    ),
  );
}

/// Builds again when whether its tab is expanded changes, as when the mode
/// changes or a swipe in expanded mode changes the active tab, or whether
/// the tab has a stand-in, without the rest of the grid.
class _TabCellBuilder<T> extends StatefulWidget {
  final TabOverviewController<T> controller;
  final _TabEntry<T> entry;
  final WidgetBuilder builder;

  const _TabCellBuilder({
    required this.controller,
    required this.entry,
    required this.builder,
  });

  @override
  State<_TabCellBuilder<T>> createState() => _TabCellBuilderState<T>();
}

class _TabCellBuilderState<T> extends State<_TabCellBuilder<T>> {
  late bool _expanded;
  late bool _hasStandIn;

  @override
  void initState() {
    super.initState();
    _listenTo(widget.controller, widget.entry);
  }

  @override
  void didUpdateWidget(_TabCellBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.entry != widget.entry) {
      _stopListeningTo(oldWidget.controller, oldWidget.entry);
      _listenTo(widget.controller, widget.entry);
    }
  }

  @override
  void dispose() {
    _stopListeningTo(widget.controller, widget.entry);
    super.dispose();
  }

  void _listenTo(TabOverviewController<T> controller, _TabEntry<T> entry) {
    controller
      ..addActiveTabChangedListener(_handleChange)
      ..addModeChangedListener(_handleModeChanged);
    entry.addListener(_handleChange);
  }

  void _stopListeningTo(
    TabOverviewController<T> controller,
    _TabEntry<T> entry,
  ) {
    controller
      ..removeActiveTabChangedListener(_handleChange)
      ..removeModeChangedListener(_handleModeChanged);
    entry.removeListener(_handleChange);
  }

  void _handleModeChanged(TabOverviewMode _) => _handleChange();

  void _handleChange() {
    if (widget.controller.isTabExpanded(widget.entry.tab) != _expanded ||
        widget.entry.hasStandIn != _hasStandIn) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    _expanded = widget.controller.isTabExpanded(widget.entry.tab);
    _hasStandIn = widget.entry.hasStandIn;
    return widget.builder(context);
  }
}
