part of 'board.dart';

/// A launch is a sliding window over the old body followed by the traced path.
/// Split at the true 3D edge so both strips meet when the cube rotates.
class _FlightPainter extends CustomPainter {
  _FlightPainter(this.turn, this.orbit, this.style, this.clock)
    : super(repaint: clock);
  final Turn turn;
  final Orbit orbit;
  final BoardStyle style;
  final AnimationController clock;

  static int duration(Turn turn) => turn.flights.isEmpty
      ? 220
      : (turn.hit ? 390 : 450) + math.max(0, turn.flights.length - 1) * 105;

  @override
  void paint(Canvas c, Size size) {
    final view = Projection(turn.after.puzzle.shape, size, orbit);
    final ms = clock.value * duration(turn);
    for (final (i, flight) in turn.flights.indexed) {
      final t = ((ms - 105 * i) / (turn.hit ? 390 : 450)).clamp(.0, 1.0);
      if (t < 1 || flight.trace.outcome == Outcome.park) {
        _flight(c, view, flight, t);
      }
    }
    final s = turn.after;
    if (s.snake.isNotEmpty && !turn.hit && view.visible(s.snake.first.side)) {
      final patrol = s.puzzle.patrol;
      final k = Curves.easeInOut.transform((ms / 220).clamp(.0, 1.0));
      c.save();
      view.faces[s.snake.first.side]!.apply(c);
      for (final (i, cell) in s.snake.indexed) {
        final old = patrol[(s.phase - i - 1) % patrol.length];
        _bead(c, Offset.lerp(_local(old), _local(cell), k)!, i);
      }
      c.restore();
    }
  }

  void _flight(Canvas c, Projection proj, Flight f, double t) {
    final a = f.arrow, trace = f.trace;
    final (head, dir) = a.tips[f.tip];
    final split = a.cells.indexOf(head);
    var body = a.cells.take(split + 1).toList();
    var branch = a.cells.skip(split).toList().reversed.toList();
    if (branch.length > body.length) (body, branch) = (branch, body);
    final trail = [...body, for (final next in trace.route.skip(1)) next.$1];
    final end = trace.route.last;
    final launch = body.length - 1.0;
    final distance = trace.route.length - 1.0;
    final endIndex = launch + distance;
    final cut = trace.outcome == Outcome.cut;
    final hit = trace.blocked;
    final parked = trace.outcome == Outcome.park;
    final pulse = hit
        ? t < .36
              ? Curves.easeIn.transform(t / .36)
              : 1 - Curves.easeOutBack.transform((t - .36) / .64)
        : 0.0;
    final u = Curves.easeInQuad.transform((t / .86).clamp(.0, 1.0));
    final shift = hit
        ? math.max(.0, pulse) * math.max(.19, distance - .67)
        : parked
        ? distance * Curves.easeOutCubic.transform(t)
        : cut
        ? 0.0
        : (endIndex + 3) * u;
    final fade = hit || parked
        ? 1.0
        : cut
        ? 1.0 - t
        : (1 - (t - .52) / .34).clamp(.0, 1.0);
    final base = style.ink(a);
    final tint = hit
        ? Color.lerp(
            base,
            const Color(0xffed264c),
            math.sin(math.pi * t).clamp(.0, 1.0),
          )!
        : base;
    final color = tint.withValues(alpha: fade);
    final tailStart = parked
        ? (endIndex - .32) * Curves.easeOutCubic.transform(t)
        : cut
        ? launch * t
        : shift;

    if (fade > 0) {
      if (branch.length > 1) {
        _segment(
          c,
          proj,
          branch,
          math.min(
            branch.length - 1.0,
            hit ? shift : (branch.length - 1) * math.min(1.0, t * 2.6),
          ),
          branch.length - 1.0,
          color,
        );
      }
      _segment(
        c,
        proj,
        trail,
        tailStart,
        launch + shift,
        color,
        headDir: dir,
        exitDir: end.$2,
      );
    }
    if (t == 0) return;
    final center = hit ? proj.at(end.$1) : proj.at(head);
    if (proj.visible((hit ? end.$1 : head).side)) {
      final v = hit ? ((t - .29) / .71).clamp(.0, 1.0) : t;
      if (v > 0) {
        _burst(
          c,
          center,
          v,
          hit ? const Color(0xffea2a4f) : base,
          a.id,
          math.min(42, proj.scale * .75),
        );
      }
    }
  }

  /// Draw each clipped span in face coordinates to keep widths and heads
  /// correctly foreshortened. Half a cell lies on either side of a seam.
  void _segment(
    Canvas c,
    Projection proj,
    List<Cell> path,
    double start,
    double end,
    Color color, {
    Dir? headDir,
    Dir? exitDir,
  }) {
    final points = <Offset>[];
    var face = path.first.side;
    var heading = _step(headDir ?? Dir.up);
    void flush({bool tip = false}) {
      if (points.isEmpty) return;
      if (proj.visible(face)) {
        c.save();
        proj.faces[face]!.apply(c);
        if (points.length > 1) {
          final stroke = _softLine(points, .24);
          c.drawPath(
            stroke,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = .30
              ..strokeCap = StrokeCap.round
              ..color = Colors.white.withValues(alpha: color.a * .58),
          );
          c.drawPath(
            stroke,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = .224
              ..strokeCap = StrokeCap.round
              ..color = color,
          );
        }
        if (tip && headDir != null) _head(c, points.last, heading, color);
        c.restore();
      }
      points.clear();
    }

    void add(Offset a, Offset b, double at, double length) {
      final lo = math.max(start, at), hi = math.min(end, at + length);
      if (hi <= lo) return;
      if (points.isEmpty) points.add(Offset.lerp(a, b, (lo - at) / length)!);
      points.add(Offset.lerp(a, b, (hi - at) / length)!);
      heading = (b - a) / length;
    }

    if (path.length == 1 && headDir != null && end == 0) {
      points.add(_local(path.first) - heading * .32);
      points.add(_local(path.first));
    }
    for (var i = 1; i < path.length; i++) {
      final prev = path[i - 1], here = path[i];
      final a = _local(prev), b = _local(here);
      if (prev.side == here.side) {
        add(a, b, i - 1.0, 1);
      } else {
        final out = _step(prev.side.directionOf(here.side)) * .5;
        final into = _step(here.side.directionOf(prev.side)) * .5;
        add(a, a + out, i - 1.0, .5);
        flush(tip: end <= i - .5);
        face = here.side;
        add(b + into, b, i - .5, .5);
      }
    }
    if (exitDir != null && end > path.length - 1) {
      final d = end - path.length + 1;
      final a = _local(path.last);
      add(a, a + _step(exitDir) * d, path.length - 1.0, d);
    }
    flush(tip: true);
  }

  void _burst(
    Canvas canvas,
    Offset center,
    double t,
    Color color,
    int seed,
    double radius,
  ) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * (1 - t) + .4
      ..color = Colors.white.withValues(alpha: .78 * (1 - t));
    canvas.drawCircle(center, radius * (.24 + t), pen);
    for (var i = 0; i < 11; i++) {
      final angle = i * 2.4 + seed;
      final offset = Offset.fromDirection(
        angle,
        radius * (.8 + (i % 4) * .33) * (2 * t - t * t),
      );
      final p = center + offset + Offset(0, radius * t * t * .81);
      final ink = i % 3 == 0
          ? Colors.white
          : i.isEven
          ? const Color(0xffffce40)
          : color;
      canvas.drawLine(
        p,
        p + Offset.fromDirection(angle, radius * .24 * (1 - t)),
        pen
          ..strokeCap = StrokeCap.round
          ..strokeWidth = (1 - t) * 4.5 + .1
          ..color = ink.withValues(alpha: 1 - t),
      );
    }
  }

  @override
  bool shouldRepaint(_FlightPainter old) =>
      old.turn != turn || old.orbit != orbit || old.style != style;
}

void _bead(Canvas canvas, Offset p, int i) {
  final paint = Paint();
  canvas.drawCircle(p, .39 - .048 * i, paint..color = const Color(0xff783288));
  canvas.drawCircle(p, .32 - .046 * i, paint..color = const Color(0xffb74db4));
  if (i == 0) {
    for (final dx in [-.12, .12]) {
      canvas.drawCircle(
        p + Offset(dx, -.04),
        .078,
        paint..color = Colors.white,
      );
    }
  }
}

/// Ballistic confetti. It repaints only while the result animation runs.
class Celebration extends CustomPainter {
  Celebration(this.t);
  final double t;
  @override
  void paint(Canvas c, Size size) {
    if (t <= 0 || t >= 1) return;
    const colors = [
      Color(0xffffcb35),
      Color(0xff62ecdb),
      Color(0xffff7e9d),
      Color(0xff79baff),
      Color(0xfff4f6ff),
    ];
    final random = math.Random(217);
    final paint = Paint();
    for (var i = 0; i < 76; i++) {
      final u = (t - random.nextDouble() * .14).clamp(0.0, 1.0);
      final x =
          size.width * (i.isEven ? .1 : .9) +
          (i.isEven ? 1 : -1) *
              u *
              size.width *
              (.1 + random.nextDouble() * 1.3);
      final y =
          size.height *
          (.65 - u * (1.5 + random.nextDouble() * 1.4) + 3.1 * u * u);
      c.save();
      c.translate(x, y);
      c.rotate(i + u * 13);
      c.scale(math.cos(i * 1.8 + u * 19), 1);
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-3, -6, 6, 12),
          const Radius.circular(1.5),
        ),
        paint..color = colors[i % colors.length].withValues(alpha: (1 - t * t)),
      );
      c.restore();
    }
  }

  @override
  bool shouldRepaint(Celebration old) => old.t != t;
}
