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

part of 'tab_overview.dart';

/// The expanded pager, from [TabOverviewController.pageProgress].
///
/// * `page` is fractional, starting at zero, increasing in tab order (a
///   swipe left in LTR, right in RTL). With [TabOverview.allowPageSwipes]
///   false and no [TabOverview.onTrailingSwipe], pulling beyond an edge can
///   take `page` below zero or above the last index, by the visible stretch
///   divided by the page stride. Other edge bounce is clamped.
/// * `edgeDisplacement` is the visible stretch in viewport widths, negative
///   before the first tab and positive past the last, independent of text
///   direction. Multiply its absolute value by a linked bar's width to
///   match the pull. It is zero between tabs and on a trailing swipe.
/// * `settledTab` and `settledIndex` stay on the last real page at rest
///   until the pager lands, even as [TabOverviewController.activeTab]
///   follows the page crossing the middle.
/// * `isScrolling` covers the drag and the animation that settles it, or a
///   programmatic scroll. `isCanceled` marks a pointer cancellation, from
///   the turn back through the stop, until the next scroll or selection.
/// * `trailingProgress` is 0 to 1 from the last tab to the optional
///   [TabOverview.onTrailingSwipe] destination, otherwise zero. There
///   `page` can reach the tab count; don't use it as a tab index.
typedef TabPageProgress<T> = ({
  double page,
  double edgeDisplacement,
  T settledTab,
  int settledIndex,
  bool isScrolling,
  bool isCanceled,
  double trailingProgress,
});

// A resize can start a scroll during layout. Keep the value current for
// the pager, but let siblings rebuild only after the frame. Never capture
// a snapshot here: a newer scroll, selection or detach can supersede it.
class _PageProgressNotifier<T> extends ValueNotifier<TabPageProgress<T>?> {
  _PageProgressNotifier() : super(null);

  bool _pending = false;

  @override
  void notifyListeners() {
    final binding = WidgetsBinding.instance;
    if (binding.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      _pending = false;
      super.notifyListeners();
    } else if (!_pending && hasListeners) {
      _pending = true;
      binding.addPostFrameCallback((_) {
        if (!_pending) return;
        _pending = false;
        super.notifyListeners();
      });
    }
  }

  @override
  void dispose() {
    _pending = false;
    super.dispose();
  }
}
