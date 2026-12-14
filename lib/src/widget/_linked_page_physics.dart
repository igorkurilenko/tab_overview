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

// Shared by the physics copies Flutter builds for one expanded pager.
// Keep the destination in pages so a relayout can resume the same glide.
class _LinkedPageFling {
  int? _target;
  Stopwatch? _contact;
  double _heldVelocity = 0;

  bool get active => _contact != null || _target != null;

  void hold() {
    _contact = GestureBinding.instance.samplingClock.stopwatch()..start();
    _heldVelocity = 0;
  }

  void stop() {
    _contact = null;
    _target = null;
  }

  // A quick second flick can catch the first before it has even crossed
  // halfway. Advance past its destination, not just past the current page.
  double _release(double page, double extent, double velocity) {
    final contact = _contact;
    if (contact == null) return velocity; // Resuming after a resize.
    _contact = null;
    final repeat =
        _target != null &&
        contact.elapsed < const Duration(milliseconds: 250) &&
        velocity != 0 &&
        velocity.sign == _heldVelocity.sign;
    if (repeat) velocity += _heldVelocity;

    // A gentle fling turns one page. Project a quarter second of travel
    // to choose how many more pages a faster one should coast through.
    final projected = (page + velocity * .25 / extent).round();
    final from = repeat ? _target! : page;
    _target = switch (velocity) {
      > 0 => max(projected, max(page, from).floor() + 1),
      < 0 => min(projected, min(page, from).ceil() - 1),
      _ => page.round(),
    };
    return velocity;
  }

  Simulation? glide(PageMetrics position, double velocity) {
    final extent = position.viewportDimension * position.viewportFraction;
    // PageMetrics.page already clamps to the real tab. Let tension alone
    // bring the page back, even on a fast release beyond either edge.
    velocity = _release(
      position.page!,
      extent,
      position.outOfRange ? 0 : velocity,
    );
    final first = position.minScrollExtent;
    final last = position.maxScrollExtent;
    // A wide page has a leading inset. Use the actual end extents too:
    // multiplying by the fraction can round differently from sliver layout.
    final lastIndex = ((last - first) / extent).round();
    final target = _target! >= lastIndex
        ? last
        : first + max(0, _target!) * extent;
    final distance = target - position.pixels;
    if (distance.abs() < precisionErrorTolerance) {
      // Releasing a tap at rest sends no ScrollEnd to clear the target.
      stop();
      return null;
    }

    // A critically damped spring approaches monotonically if its starting
    // speed is at most frequency * distance. Brake for the actual remaining
    // distance, especially when the first or last tab cuts a fling short.
    final frequency = 20 / sqrt(max(1, distance.abs() / extent));
    final speed = min(velocity.abs(), frequency * distance.abs());
    return _SettlingPageSpring(
      SpringSimulation(
        SpringDescription(
          mass: 1,
          stiffness: frequency * frequency,
          damping: 2 * frequency,
        ),
        position.pixels,
        target,
        distance.sign * speed,
        snapToEnd: true,
        tolerance: const Tolerance(distance: .02, velocity: .4),
      ),
    );
  }
}

// Long glides need a softer spring at launch, but waiting out its last few
// pixels keeps the editor disabled. Advance the spring clock progressively:
// only 0.4 ms extra at 100 ms, already 250 ms extra at 500 ms. Both the
// release velocity and acceleration are preserved; the spring still decides
// when the page has settled.
class _SettlingPageSpring extends Simulation {
  final SpringSimulation _spring;

  _SettlingPageSpring(this._spring);

  static const _tailCompression = 4.0;

  double _springTime(double t) => t + _tailCompression * t * t * t * t;

  @override
  double x(double time) => _spring.x(_springTime(time));

  @override
  double dx(double time) {
    // A new touch must catch the velocity on screen, in real seconds.
    final clockRate = 1 + 4 * _tailCompression * time * time * time;
    return _spring.dx(_springTime(time)) * clockRate;
  }

  @override
  bool isDone(double time) => _spring.isDone(_springTime(time));
}

class _LinkedPagePhysics extends PageScrollPhysics {
  final _LinkedPageFling fling;
  final ValueListenable<TabPageProgress<Object?>?> progress;

  const _LinkedPagePhysics(this.fling, this.progress, {super.parent});

  @override
  _LinkedPagePhysics applyTo(ScrollPhysics? ancestor) =>
      _LinkedPagePhysics(fling, progress, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    final page = progress.value?.page;
    final width = newPosition.viewportDimension;
    if (page != null &&
        newPosition is PageMetrics &&
        width > 0 &&
        width != oldPosition.viewportDimension) {
      // Flutter reads the old pixels with the *new* leading inset of wide
      // pages. Use our last reported page instead, even during a hold. Match
      // PageController's multiplication order so idle layout needs no snap.
      final pixels =
          newPosition.minScrollExtent +
          page * width * newPosition.viewportFraction;
      final last = newPosition.maxScrollExtent;
      return (pixels - last).abs() < precisionErrorTolerance ? last : pixels;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    // A return from an edge is not a fling to build momentum on. Move
    // inward immediately, without retracing the resisted finger travel.
    final delta = position.outOfRange
        ? offset
        : super.applyPhysicsToUserOffset(position, offset);
    final toEdge = delta > 0
        ? position.pixels - position.minScrollExtent
        : position.maxScrollExtent - position.pixels;
    final free = max(0.0, toEdge);
    final pull = delta.abs() - free;
    if (position.outOfRange || pull > 0) fling._heldVelocity = 0;
    if (pull <= 0) return delta;

    // Resist only the part outside the edge. Each additional pull uses a
    // fraction of the remaining stretch, independent of event frequency.
    final limit = position.viewportDimension * .25;
    final remaining = max(0.0, limit + min(0.0, toEdge));
    final stretch = remaining * (1 - exp(-.55 * pull / limit));
    return delta.sign * (free + stretch);
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    // Let the resisted drag through on clamping platforms as well.
    if (fling._contact != null &&
        (value < position.minScrollExtent ||
            value > position.maxScrollExtent)) {
      return 0;
    }
    return super.applyBoundaryConditions(position, value);
  }

  @override
  double carriedMomentum(double existingVelocity) {
    // ScrollPosition samples this velocity at pointer down. Combine it at
    // release, once, instead of also applying the platform's momentum.
    fling._heldVelocity = existingVelocity;
    return 0;
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (fling.active &&
        position is PageMetrics &&
        position.viewportDimension > 0) {
      return fling.glide(position, velocity);
    }
    return super.createBallisticSimulation(position, velocity);
  }
}
