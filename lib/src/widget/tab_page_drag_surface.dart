// Copyright 2026 Igor Kurilenko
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

/// Lets a horizontal drag on [child] turn the expanded pages of [controller],
/// as a drag on a page does. Wrap the free space in a sibling bar, leaving
/// text fields, buttons and other gesture targets outside.
///
/// Takes no drag without a scrollable expanded page or during a tab flight.
class TabPageDragSurface<T> extends StatelessWidget {
  /// The same controller as the [TabOverview].
  final TabOverviewController<T> controller;

  /// The area to drag, including its empty space.
  final Widget child;

  /// Creates another place to drag the overview's pages.
  const TabPageDragSurface({
    super.key,
    required this.controller,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    key: ObjectKey(controller),
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    gestures: {
      _PageDrag: GestureRecognizerFactoryWithHandlers<_PageDrag>(
        () => _PageDrag(controller, context),
        (drag) =>
            drag.gestureSettings = MediaQuery.maybeGestureSettingsOf(context),
      ),
    },
    child: child,
  );
}

// As in Scrollable: hold on down, then let the position handle direction,
// thresholds, overscroll and momentum. Resolve the position at pointer down:
// the pages can come and go without the surface rebuilding.
class _PageDrag extends HorizontalDragGestureRecognizer {
  final TabOverviewController<Object?> controller;
  final BuildContext context;
  ScrollHoldController? _hold;
  Drag? _drag;

  _PageDrag(this.controller, this.context) {
    onlyAcceptDragOnThreshold = true;
    onDown = (_) => _hold = controller._pages?.holdPage(() => _hold = null);
    onStart = (details) {
      if (_hold == null) return;
      _drag = _position?.drag(details, () => _drag = null);
      // A position taking the drag releases the hold itself.
      _hold?.cancel();
    };
    onUpdate = (details) => _drag?.update(details);
    onEnd = (details) => _drag?.end(details);
    // A tap (no accepted drag) releases a hold at the nearest page.
    onCancel = () => _hold?.cancel();
  }

  ScrollPosition? get _position => controller._pages?.dragTarget?.$1;

  bool _prepare() {
    final target = controller._pages?.dragTarget;
    if (target == null) return false;
    final (position, behavior) = target;
    supportedDevices = behavior.dragDevices;
    velocityTrackerBuilder = behavior.velocityTrackerBuilder(context);
    multitouchDragStrategy = behavior.getMultitouchDragStrategy(context);
    minFlingDistance = position.physics.minFlingDistance;
    minFlingVelocity = position.physics.minFlingVelocity;
    maxFlingVelocity = position.physics.maxFlingVelocity;
    return true;
  }

  @override
  bool isPointerAllowed(PointerEvent event) =>
      _prepare() && super.isPointerAllowed(event);

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) =>
      _prepare() && super.isPointerPanZoomAllowed(event);

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerCancelEvent) _cancel();
    super.handleEvent(event);
  }

  void _cancel() {
    // A second touch may have caught a fling but not started a drag yet.
    if (_hold == null && _drag == null) return;
    controller._pages?.cancelDrag();
    _hold?.cancel();
    _drag?.cancel();
  }

  @override
  void dispose() {
    // Rejecting a pending gesture in super.dispose must not release it as
    // a tap. If only the surface went away, cancel after the build.
    onCancel = null;
    if (_hold != null || _drag != null) scheduleMicrotask(_cancel);
    super.dispose();
  }
}
