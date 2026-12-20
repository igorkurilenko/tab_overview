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

/// Where a tab shows: as its thumbnail, in the grid, or as its page.
enum _TabSide {
  thumbnail,
  page;

  /// The tab's other side.
  _TabSide get other => this == thumbnail ? page : thumbnail;
}

/// The heroes on one visit to a thumbnail or page. Keep the measurements
/// of the side we came from, not the whole visit: a diverted shuttle may
/// still show those parts after the same side lays them out differently.
class _TabVisit {
  _TabVisit(this.side);

  final _TabSide side;
  Map<Object, Size>? sourceSizes;
  final partSizes = <Object, Size>{};

  // hero_here measures a hero's transformed origin but uses its layout
  // size. The page hero already has its pulled size; the parts inside
  // FittedTab still have their full layout sizes.
  double sourcePull = 0;
  double sourceScale = 1;

  RectTween partTween(Rect? begin, Rect? end) {
    if (sourceScale != 1 && begin != null) {
      begin = begin.topLeft & (begin.size * sourceScale);
    }
    return RectTween(begin: begin, end: end);
  }
}

/// Builds the heroes of a tab, on its thumbnail and on its page: the tab's
/// own, its remove button's, and those of its parts, its [TabHero]s. All of
/// them fly between the thumbnail and the page on the tab's flight.
mixin _TabHeroes<T> {
  TabOverviewController<T> get controller;

  TabOverview<T> get overview;

  // What each of a tab's heroes is: the tab itself, its remove button, or one
  // of its parts, by the part's tag.
  static const _tabRole = 'tab';
  static const _removeButtonRole = 'remove button';
  static Object _partRole(Object tag) => ('part', tag);

  // A hero's tag and keys hold the tab's entry, which is equal only to
  // itself. So a tab's heroes pair with each other only, whatever the tab's
  // equality and hash code do, and a tab removed and added again pairs with
  // none of its old heroes. Each key lasts for one visit to its side.
  static bool isTabTag(Object tag) => tag is (_TabEntry<Object?>, Object);

  // The hero that's [role] on [side] of [entry]'s tab, whose flight runs as
  // [flight] says and turns wherever the tab is asked to go next.
  HeroHere _hero(
    _TabEntry<T> entry,
    Object role,
    _TabSide side,
    _FlightWiring flight, {
    HeroHereFlightShuttleBuilder? shuttle,
    HeroHereFlightRectTweenFactory? rectTweenFactory,
    required Widget child,
  }) {
    final visit = entry.visit(side);
    return HeroHere(
      tag: (entry, role),
      key: ValueKey((entry, role, visit)),
      payload: visit,
      flightRedirect: HeroHereFlightRedirect.divert,
      flightAnimationControllerFactory: flight.controller,
      flightAnimationFactory: flight.animation,
      forwardFlightAnimation: flight.forward,
      flightShuttleBuilder: shuttle,
      rectTweenFactory: rectTweenFactory,
      child: child,
    );
  }

  HeroHere tabHero(
    _TabEntry<T> entry, {
    required _TabSide side,
    required Widget child,
  }) => _hero(
    entry,
    _tabRole,
    side,
    controller._flights.leaderOf(entry, toPage: side == _TabSide.page),
    // A thumbnail of the app's own isn't its tab's page, so the flight
    // zooms one into the other. The default thumbnail is the page, which
    // flies alone.
    shuttle: (context, animation, fromHero, toHero) =>
        overview.tabThumbnailBuilder == null
        ? _InTabShuttle(entry: entry, child: toHero.child)
        : _ZoomingTab<T>(
            overview: overview,
            entry: entry,
            pageShown: _PageShown(
              animation,
              entry,
              toPage: (toHero.payload as _TabVisit).side == _TabSide.page,
            ),
          ),
    child: child,
  );

  // The page's button is hidden, so the flight fades between the page's and
  // the thumbnail's, either way.
  HeroHere removeButtonHero(
    _TabEntry<T> entry, {
    required _TabSide side,
    required Widget child,
  }) => _hero(
    entry,
    _removeButtonRole,
    side,
    controller._flights.followerOf(entry),
    shuttle: side == _TabSide.page ? _buildRemoveButtonFlightShuttle : null,
    child: child,
  );

  /// Wraps what [TabOverview.tabBuilder] or [TabOverview.tabThumbnailBuilder]
  /// builds for [entry]'s tab, on its [side], so its [TabHero]s fly.
  Widget placeTab(
    _TabEntry<T> entry, {
    required _TabSide side,
    required Widget child,
  }) => _TabPlace(
    entry: entry,
    side: side,
    buildPart: (part) => _partHero(entry, side, part),
    child: child,
  );

  // The hero of the part of [entry]'s tab that a [TabHero] with [tag] is,
  // on its [side], which flies in step with the tab.
  Widget _partHero(_TabEntry<T> entry, _TabSide side, TabHero part) {
    final tag = part.tag;
    final role = _partRole(tag);
    final visit = entry.visit(side);
    return _hero(
      entry,
      role,
      side,
      controller._flights.followerOf(entry, part: tag),
      rectTweenFactory: side == _TabSide.thumbnail ? visit.partTween : null,
      shuttle: (context, animation, fromHero, toHero) => _buildPartShuttle(
        animation: animation,
        tag: tag,
        destination: toHero.payload as _TabVisit,
        from: fromHero.child,
        to: toHero.child as _LaidOutSize,
      ),
      child: _LaidOutSize(
        onLayout: (size) => visit.partSizes[tag] = size,
        keepTextSize: part.keepTextSize,
        child: part.child,
      ),
    );
  }

  static Widget _buildRemoveButtonFlightShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroHere fromHero,
    HeroHere toHero,
  ) => Stack(
    children: [
      FadeTransition(
        opacity: ReverseAnimation(animation),
        child: fromHero.child,
      ),
      FadeTransition(opacity: animation, child: toHero.child),
    ],
  );
}
