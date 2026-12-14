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

class _ExpandedTab<T> extends StatefulWidget {
  final TabOverview<T> overview;

  const _ExpandedTab({super.key, required this.overview});

  @override
  State<_ExpandedTab<T>> createState() => _ExpandedTabState<T>();
}

class _ExpandedTabState<T> extends State<_ExpandedTab<T>>
    with _TabHeroes<T>
    implements _PagesView {
  late final PageController pageController;

  _TabOverviewModel<T> get model => controller._model;

  @override
  TabOverview<T> get overview => widget.overview;

  @override
  TabOverviewController<T> get controller => overview.controller;

  @override
  void initState() {
    super.initState();
    pageController = PageController(
      initialPage: controller.activeIndex ?? 0,
      // The selection lives in the overview controller. Never restore a
      // position from a previous controller, or a trailing page.
      keepPage: false,
      viewportFraction: _kExpandedTabPageViewportFraction,
    );
    controller._attachPages(this);
  }

  @override
  void didUpdateWidget(_ExpandedTab<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.overview.onTrailingSwipe != null) != _hasTrailingPage) {
      _renderPages?.markNeedsLayout();
      if (!_hasTrailingPage) {
        _swiping = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_current &&
              (controller.pageProgress.value?.trailingProgress ?? 0) > 0) {
            jumpToPage(model.tabCount - 1);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    controller._detachPages(this);
    pageController.dispose();
    super.dispose();
  }

  bool get _current =>
      mounted && identical(controller._pages, this) && controller.expanded;

  bool get _hasTrailingPage => overview.onTrailingSwipe != null;

  // A jump, such as one for a tab inserted before the active tab, is one
  // change of selection, not a swipe. Its scroll notifications still have
  // the old extents until the next layout.
  int? _jumpingTo;
  bool _swiping = false;

  @override
  void jumpToPage(int page, {bool canceled = false}) {
    _swiping = false;
    _jumpingTo = page;
    try {
      pageController.jumpToPage(page);
    } finally {
      _jumpingTo = null;
    }
    if (_current) controller._reportPage(page, canceled: canceled);
  }

  // The pages built again, for the tabs as they are now. A tab added or
  // removed off screen changes no page on screen, so the page view's sliver
  // would skip its next layout and keep the scroll extent it had. A jump or
  // a scroll to a page past it would then stop short, and the view would
  // report the page it stopped at, making that tab active.
  @override
  void stateChanged() {
    setState(() {});
    _renderPages?.markNeedsLayout();
  }

  // The page view's sliver.
  RenderSliverMultiBoxAdaptor? get _renderPages =>
      _sliverScrolledBy<RenderSliverMultiBoxAdaptor>(pageController);

  @override
  void animateToPage(
    int index, {
    required Duration duration,
    required Curve curve,
  }) {
    _swiping = false;
    if (duration == Duration.zero) {
      jumpToPage(index);
      return;
    }
    pageController.animateToPage(index, duration: duration, curve: curve);
  }

  @override
  (ScrollPosition, ScrollBehavior)? get dragTarget {
    if (!_current ||
        controller.isTransitioning ||
        controller.activeTab == null ||
        !pageController.hasClients) {
      return null;
    }
    final position = pageController.position;
    final behavior = overview.scrollBehavior ?? ScrollConfiguration.of(context);
    // Only the PageView's own input is disabled. A linked drag still
    // respects the app's scroll behavior and drives the same position.
    final physics = overview.allowPageSwipes
        ? position.physics
        : behavior.getScrollPhysics(context);
    if (!position.hasContentDimensions ||
        position.viewportDimension == 0 ||
        !physics.shouldAcceptUserOffset(position)) {
      return null;
    }
    return (position, behavior);
  }

  // Flutter can deliver a pointer cancel as a drag end with a velocity.
  // Interrupt the drag before that fling, even past the halfway point.
  @override
  void cancelDrag() {
    if (!_current || !_swiping) return;
    final progress = controller.pageProgress.value;
    if (progress == null) return;
    if (controller.scrollTransition.duration == Duration.zero) {
      jumpToPage(progress.settledIndex, canceled: true);
      return;
    }
    _swiping = false;
    controller._reportPage(
      progress.settledIndex,
      scrollingAt: progress.page,
      canceled: true,
    );
    _turnBack(progress.settledIndex);
  }

  void _turnBack(int index) {
    final transition = controller.scrollTransition;
    animateToPage(
      index,
      duration: transition.duration,
      curve: transition.curve,
    );
  }

  void _pageChanged(int index) {
    if (_current &&
        model.tabCount > 0 &&
        (_jumpingTo == null || index == _jumpingTo)) {
      controller._handleExpandedTabPageChanged(min(index, model.tabCount - 1));
    }
  }

  bool _scroll(ScrollNotification notification) {
    if (notification.depth != 0 || _jumpingTo != null || !_current) {
      return false;
    }
    final progress = controller.pageProgress.value;
    if (progress == null) return false;
    if (notification is ScrollStartNotification ||
        notification is ScrollUpdateNotification) {
      final starting = notification is ScrollStartNotification;
      if (starting) _swiping = notification.dragDetails != null;
      // PageMetrics on the notification omits the leading inset of pages
      // wider than the viewport. The controller accounts for it.
      controller._reportPage(
        progress.settledIndex,
        scrollingAt: pageController.page,
        canceled: !starting && progress.isCanceled,
      );
    } else if (notification is ScrollEndNotification) {
      // Flutter is still changing activities. A callback here can itself
      // add a tab or start another scroll.
      scheduleMicrotask(_settle);
    }
    return false;
  }

  bool get _canSettle =>
      _current &&
      pageController.hasClients &&
      !pageController.position.isScrollingNotifier.value;

  void _settle() {
    if (!_canSettle) return;
    final progress = controller.pageProgress.value;
    if (progress == null || !progress.isScrolling) return;
    final page = pageController.page!;
    // Touching a moving page holds it between tabs, not a selection.
    if (page != page.roundToDouble()) return;
    final swipe = _swiping;
    _swiping = false;
    if (page < model.tabCount) {
      controller._reportPage(page.toInt(), canceled: progress.isCanceled);
    } else {
      try {
        if (swipe) overview.onTrailingSwipe?.call();
      } finally {
        // Even a failed callback mustn't strand the pager here. Leave any
        // new selection or scroll the callback started alone.
        if (_canSettle && controller.pageProgress.value == progress) {
          _turnBack(model.tabCount - 1);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = model.tabCount;
    return Listener(
      onPointerCancel: overview.allowPageSwipes ? (_) => cancelDrag() : null,
      child: NotificationListener<ScrollNotification>(
        onNotification: _scroll,
        child: PageView.builder(
          controller: pageController,
          scrollBehavior: overview.scrollBehavior,
          physics: overview.allowPageSwipes
              ? null
              : const NeverScrollableScrollPhysics(),
          onPageChanged: _pageChanged,
          itemCount: count + (_hasTrailingPage && count > 0 ? 1 : 0),
          itemBuilder: _buildPage,
        ),
      ),
    );
  }

  Widget _buildPage(BuildContext context, int index) {
    if (index == model.tabCount) {
      return FractionallySizedBox(
        widthFactor: 1 / pageController.viewportFraction,
        child: overview.trailingPageBuilder?.call(context),
      );
    }
    final entry = model.entryAt(index);
    return FractionallySizedBox(
      // The page goes with its tab when a tab before it is removed, so
      // the tab's content keeps its State. Moved by a global key rather
      // than by findChildIndexCallback: a page moved that way has no
      // place in the view until the view lays it out, and a flight to
      // the tab's page measures it before then, as the flight builds
      // while the overview lays out. A page moved by its key is away,
      // which the flight waits out.
      key: entry.pageKey,
      widthFactor: 1 / pageController.viewportFraction,
      // Around the remove button's hero too, so its flight sets off
      // from where the pull left the page.
      child: _PullToCollapse<T>(
        overview: overview,
        entry: entry,
        child: _buildExpandedTab(context, entry),
      ),
    );
  }

  Widget _buildExpandedTab(BuildContext context, _TabEntry<T> entry) {
    final tab = entry.tab;
    Widget tabWidget = FittedTab(
      child: placeTab(
        entry,
        side: _TabSide.page,
        child: overview.tabBuilder(context, tab),
      ),
    );
    tabWidget = _TabDecoration<T>(
      overview: overview,
      entry: entry,
      onPage: true,
      pull: entry.pull,
      child: tabWidget,
    );
    tabWidget = _TabPresence(
      animation: entry.presence ?? kAlwaysCompleteAnimation,
      curve: entry.presenceCurve,
      child: tabWidget,
    );

    return Stack(
      children: [
        Positioned.fill(
          child: tabHero(entry, side: _TabSide.page, child: tabWidget),
        ),
        if (overview._isRemovable(tab))
          removeButtonHero(
            entry,
            side: _TabSide.page,
            child: IgnorePointer(
              ignoring: true,
              child: Opacity(
                opacity: 0,
                child: overview._buildRemoveTabButton(context, tab),
              ),
            ),
          ),
      ],
    );
  }
}
