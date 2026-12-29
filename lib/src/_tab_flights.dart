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

part of 'tab_overview.dart';

/// What a hero asks of a flight it's in, as hero_here asks it: the
/// controller that drives the flight, the animation the flight runs on, and
/// the start of each of its runs.
typedef _FlightWiring = ({
  HeroHereFlightAnimationControllerFactory controller,
  HeroHereFlightAnimationFactory animation,
  HeroHereFlightAnimationStarter forward,
});

/// The tabs' flights between their thumbnails and their pages: which tab
/// flies where, and what hero_here's heroes ask of a tab's flight as it
/// starts, runs and ends. The controller decides when a tab is asked to fly.
class _TabFlights<T> {
  _TabFlights(this._controller);

  final TabOverviewController<T> _controller;

  /// The entries with a flight, a removed tab's among them.
  final _flying = <_TabEntry<T>>{};

  /// Tells when a tab starts or stops flying, as the grid ignores taps
  /// while any does.
  final changed = _Notifier();

  // A request can cancel a flight before the mode changes. Publish the
  // exposure after the switch, never the old mode without its flight.
  void _set(_TabEntry<T> entry, TabFlight? flight) {
    entry.flight?.animation.removeListener(updatePageShown);
    if (_shown != null) flight?.animation.addListener(updatePageShown);
    final changes = flight == null ? _flying.remove(entry) : _flying.add(entry);
    entry.flight = flight;
    if (changes) changed.notify();
  }

  bool get any => _flying.isNotEmpty;

  // Leaves the tab where it is, with no flight, nor a stand-in for one.
  void settle(_TabEntry<T> entry) {
    _set(entry, null);
    _controller._model.removeStandIn(entry);
  }

  // The flight of the tab, a removed one too, found by equality, which a tab
  // keeps with itself however its hash code changes.
  TabFlight? of(T? tab) =>
      _flying.where((entry) => entry.tab == tab).firstOrNull?.flight;

  // Only follow the flights if a foreground or an outside control asks.
  // Each flight's proxy stays with it through successive runs.
  _FrameValue<double>? _shown;

  ValueListenable<double> get pageShown {
    if (_shown == null) {
      for (final entry in _flying) {
        entry.flight!.animation.addListener(updatePageShown);
      }
      _shown = _FrameValue(_exposure);
    }
    return _shown!;
  }

  double get _exposure {
    var activeFlying = false;
    var shown = 0.0;
    for (final entry in _flying) {
      if (entry.tab == _controller.activeTab) activeFlying = true;
      shown = max(shown, entry.flight!.pageShown);
    }
    return _controller.expanded && !activeFlying ? 1 : min(1.0, shown);
  }

  void updatePageShown() => _shown?.value = _exposure;

  void dispose() {
    _shown?.dispose();
    _shown = null;
    clear();
  }

  // The overview or its controller went away, possibly before hero_here
  // even started the flights whose stand-ins the grid built.
  void clear() {
    for (final entry in _flying.toList()) {
      settle(entry);
    }
    updatePageShown();
  }

  // Asks for the tab to fly where [asked] goes, to its page or its
  // thumbnail: in [asked], which the coming switch starts, or in the flight
  // it's in, which the switch diverts.
  void ask(_TabEntry<T> entry, TabFlight asked) {
    final toPage = asked.toPage;
    final flight = entry.flight;
    if (flight == null) {
      _set(entry, asked);
    } else if (!flight.started && flight.headsToPage == toPage) {
      // Asked back to where it is before the switch, which now won't come,
      // nor a flight for its stand-in.
      settle(entry);
    } else {
      flight.ask(toPage: toPage);
    }
  }

  /// What the tab's own hero asks of its flight, which leads the flights of
  /// its other heroes. [toPage] is whether that hero is on the tab's page.
  _FlightWiring leaderOf(_TabEntry<T> entry, {required bool toPage}) => (
    controller: (vsync, duration) =>
        _createController(entry, vsync, toPage: toPage),
    animation: (controller) {
      final flight = entry.flight!;
      final animation = _animate(controller, flight);
      flight.start(animation);
      return animation;
    },
    // Each run of the tab's flight: the first, and one on each divert.
    forward: (controller, {from}) {
      final flight = entry.flight;
      final velocity = flight?.setOff();
      if (flight != null) {
        entry.leaveSide(
          flight.headsToPage ? _TabSide.thumbnail : _TabSide.page,
        );
      }
      return _runForward(controller, flight, velocity: velocity, from: from);
    },
  );

  /// What a hero that flies in step with the tab asks of its flight: its
  /// remove button's, or, with a [part] tag, that of one of its [TabHero]s,
  /// which the tab's shuttle hides the part for while it flies. It flies for
  /// as long as the tab, along the same curve or on the same spring, and
  /// flung as fast. Its hero comes after the tab's, so each run of its
  /// flight starts after the tab's run has set off.
  _FlightWiring followerOf(_TabEntry<T> entry, {Object? part}) => (
    controller: (vsync, duration) {
      if (part != null) entry.partTakesOff(part);
      final flight = entry.flight;
      return TabFlightController(
        vsync: vsync,
        duration: _transitionOf(flight).duration,
        unbounded: flight?.spring != null,
        onDispose: () {
          if (part != null) entry.partLands(part);
        },
      );
    },
    animation: (controller) => _animate(controller, entry.flight),
    forward: (controller, {from}) {
      final flight = entry.flight;
      return _runForward(
        controller,
        flight,
        velocity: flight?.runVelocity,
        from: from,
      );
    },
  );

  // hero_here asks the hero the flight lands on for its controller, else the
  // hero it leaves, as the flight starts. [toPage] is whether that's the
  // tab's page, for a flight nobody asked for.
  AnimationController _createController(
    _TabEntry<T> entry,
    TickerProvider vsync, {
    required bool toPage,
  }) {
    var flight = entry.flight;
    if (flight == null) {
      flight = TabFlight(toPage: toPage, transition: _controller.transition);
      _set(entry, flight);
      updatePageShown();
    }
    final startedFlight = flight;
    return TabFlightController(
      vsync: vsync,
      duration: flight.duration,
      unbounded: flight.spring != null,
      onDispose: () => _ended(entry, startedFlight),
    );
  }

  // A flight that's flung, or on a spring, sets its own pace. Any other
  // follows its curve.
  Animation<double> _animate(
    AnimationController controller,
    TabFlight? flight,
  ) => flight != null && (flight.velocity != null || flight.spring != null)
      ? controller
      : CurvedAnimation(parent: controller, curve: _transitionOf(flight).curve);

  // How [flight] runs, or, with none, how the controller's flights do.
  TabTransition _transitionOf(TabFlight? flight) =>
      flight?.transition ?? _controller.transition;

  // Runs a flight on its spring from [from], or where it is, at [velocity],
  // if any; or else flings it at [velocity], if it's flung, or runs it
  // forward [from] where it is told.
  static TickerFuture _runForward(
    AnimationController controller,
    TabFlight? flight, {
    double? velocity,
    double? from,
  }) {
    if (flight?.spring case final spring?) {
      return controller.animateWith(
        SpringSimulation(
          spring,
          from ?? controller.value,
          1,
          velocity ?? 0,
          tolerance: _kSpringTolerance,
          snapToEnd: true,
        ),
      );
    }
    return velocity != null
        ? controller.fling(velocity: velocity)
        : controller.forward(from: from);
  }

  // However the flight ended: landed, or stopped by a switch that left no
  // hero for it, or by the overview going away.
  void _ended(_TabEntry<T> entry, TabFlight flight) {
    if (entry.flight != flight) return; // Already cleared on detach.
    final tab = entry.tab;
    final landedOnPage = flight.headsToPage;
    if (flight.toPage == landedOnPage) {
      settle(entry);
      updatePageShown();
    } else {
      // Asked elsewhere after the switch that sent it. The next switch
      // starts a flight for that, which needs the stand-in, if any.
      flight.land();
    }

    final grid = _controller._thumbnails;
    if (landedOnPage && grid != null && !grid.thumbInView(tab)) {
      // After the frame: a flight also ends as the overview goes away.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _controller._thumbnails?.jumpToThumb(tab);
      });
    }
  }
}
