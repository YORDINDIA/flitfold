import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'game.dart';

part 'motion.dart';

class Orbit {
  const Orbit({
    this.yaw = .64,
    this.pitch = .51,
    this.zoom = 1,
    this.pan = Offset.zero,
  });
  final double yaw, pitch, zoom;
  // Fraction of the viewport. Retains the focal point across a resize.
  final Offset pan;

  Orbit drag(Offset delta, double speed) => Orbit(
    yaw: (yaw - delta.dx * speed) % (2 * math.pi),
    pitch: (pitch + delta.dy * speed).clamp(-math.pi / 2, math.pi / 2),
    zoom: zoom,
    pan: pan,
  );

  Orbit face(Face f) => Orbit(
    yaw: f.index < 4 ? f.index * math.pi / 2 : 0,
    pitch: f == Face.top
        ? math.pi / 2
        : f == Face.bottom
        ? -math.pi / 2
        : 0,
  );
}

double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;
double _cross(Offset a, Offset b) => a.dx * b.dy - a.dy * b.dx;
Offset _step(Dir d) => Offset(d.dx.toDouble(), d.dy.toDouble());
Offset _local(Cell c) => Offset(c.x + .5, c.y + .5);

/// Orthographic projection of one visible face, in units of surface cells.
/// Drawing and selection share this transform, including at fractional zoom.
class Plane {
  Plane(this.face, this.o, this.u, this.v, this.w, this.h);
  final Face face;
  final Offset o, u, v;
  final int w, h;
  Offset at(Offset xy) => o + u * xy.dx + v * xy.dy;
  Offset center(Cell c) => at(_local(c));
  Offset inverse(Offset p) {
    final delta = p - o;
    final det = _cross(u, v);
    return Offset(_cross(delta, v) / det, _cross(u, delta) / det);
  }

  void apply(Canvas canvas) => canvas.transform(
    Float64List.fromList([
      u.dx,
      u.dy,
      0,
      0,
      v.dx,
      v.dy,
      0,
      0,
      0,
      0,
      1,
      0,
      o.dx,
      o.dy,
      0,
      1,
    ]),
  );
}

class Projection {
  Projection(this.shape, this.size, this.orbit) {
    final s = math.sin(orbit.yaw), c = math.cos(orbit.yaw);
    final p = math.sin(orbit.pitch), q = math.cos(orbit.pitch);
    final x = Offset(c, s * p), y = Offset(0, -q), z = Offset(-s, c * p);
    axes = [z, x, -z, -x, y, -y];
    depth = [c * q, s * q, -c * q, -s * q, p, -p];
    final dx = x.dx.abs() * shape.width + z.dx.abs() * shape.depth;
    final dy =
        x.dy.abs() * shape.width +
        y.dy.abs() * shape.height +
        z.dy.abs() * shape.depth;
    final large = math.max(shape.width, math.max(shape.height, shape.depth));
    // Keep apparent cell size stable while orbiting, including over a pole.
    final fit = math.min(
      size.width / math.max(dx, large * 1.41),
      size.height / math.max(dy, large * 1.59),
    );
    scale = fit * .93 * orbit.zoom;
    center =
        size.center(Offset.zero) +
        Offset(orbit.pan.dx * size.width, orbit.pan.dy * size.height);
    bounds = Rect.fromCenter(
      center: center,
      width: dx * scale,
      height: dy * scale,
    );
    for (final f in Face.values) {
      final u = vector(f.east), v = vector(f.south);
      final w = shape.cols(f), h = shape.rows(f);
      final o =
          center + vector(f) * (shape.span(f) / 2) - u * (w / 2) - v * (h / 2);
      faces[f] = Plane(f, o, u, v, w, h);
    }
  }

  final Shape shape;
  final Size size;
  final Orbit orbit;
  late final List<Offset> axes;
  late final List<double> depth;
  late final double scale;
  late final Offset center;
  late final Rect bounds;
  final Map<Face, Plane> faces = {};
  Offset vector(Face f) => axes[f.index] * scale;
  Offset at(Cell c) => faces[c.side]!.center(c);
  bool visible(Face f) => depth[f.index] > .001;

  /// Select the nearest body segment, not an axis-aligned screen rectangle.
  /// Reject glancing faces, hidden faces and ambiguous hits in dense lanes.
  Play? pick(Position state, Offset point) {
    for (final plane in faces.values) {
      final facing = depth[plane.face.index];
      if (facing < .10) continue;
      final xy = plane.inverse(point);
      if (xy.dx < 0 || xy.dy < 0 || xy.dx > plane.w || xy.dy > plane.h) {
        continue;
      }
      var best = math.min(36.0, math.max(10.0, scale * .49));
      var second = double.infinity;
      Arrow? found;
      for (final a in state.pieces.values) {
        var distance = double.infinity;
        Offset? last;
        for (final cell in a.cells) {
          if (cell.side != plane.face) {
            last = null;
            continue;
          }
          final local = _local(cell);
          final prev = last ?? local;
          final segment = local - prev;
          final t = _dot(xy - prev, segment).clamp(0.0, 1.0);
          final offset = xy - (prev + segment * t);
          if (offset.distanceSquared <= .36) {
            distance = math.min(
              distance,
              (plane.u * offset.dx + plane.v * offset.dy).distance,
            );
          }
          last = local;
        }
        if (distance < best) {
          second = found == null ? second : best;
          best = distance;
          found = a;
        } else {
          second = math.min(second, distance);
        }
      }
      if (found == null || second - best < 1.3) return null;
      var tip = 0, nearest = double.infinity;
      for (final (i, (cell, dir)) in found.tips.indexed) {
        // If a folded path has multiple heads, prefer one on this face.
        if (cell.side != plane.face &&
            found.tips.any((t) => t.$1.side == plane.face)) {
          continue;
        }
        final head = at(cell) + vector(cell.side.towards(dir)) * .19;
        final d = (head - point).distanceSquared;
        if (d < nearest) {
          nearest = d;
          tip = i;
        }
      }
      return Play(found.id, tip);
    }
    return null;
  }
}

class BoardStyle {
  const BoardStyle({
    this.grid = true,
    this.accessible = false,
    this.skin = 0,
    this.night = false,
  });
  final bool grid, accessible, night;
  final int skin;
  bool get dark => skin == 2 || (night && skin == 0);
  bool get glass => skin == 3;
  (Color, Color, Color) get material => switch (skin) {
    1 => (
      const Color(0xfffff4ca),
      const Color(0xffd69c45),
      const Color(0xffb26513),
    ),
    2 => (
      const Color(0xff2b3972),
      const Color(0xff080e30),
      const Color(0xff4778b1),
    ),
    3 => (
      const Color(0xffe1fff8),
      const Color(0xff3cb9b0),
      const Color(0xff187b91),
    ),
    4 => (
      const Color(0xfffcf3ff),
      const Color(0xffa78ada),
      const Color(0xff7758b8),
    ),
    _ =>
      night
          ? (
              const Color(0xff425779),
              const Color(0xff142844),
              const Color(0xff88a4c6),
            )
          : (
              const Color(0xfffaffff),
              const Color(0xff668ac4),
              const Color(0xff627eaf),
            ),
  };

  Color ink(Arrow a) {
    const normal = [
      0xff2959da,
      0xffeb4933,
      0xff008b83,
      0xff263675,
      0xffeb4933,
      0xff2959da,
      0xff008b83,
      0xff2959da,
      0xff633dcc,
    ];
    const safe = [0xff002d6b, 0xffa54000, 0xff003f41, 0xff652153];
    const neon = [
      0xff52d8ff,
      0xffffa177,
      0xff51ecc0,
      0xffefdbff,
      0xffff81b8,
      0xff97b6ff,
    ];
    const bright = [0xfffafafa, 0xffffcc47, 0xff85ccff, 0xffffadd7];
    final colors = dark
        ? (accessible ? bright : neon)
        : accessible
        ? safe
        : normal;
    return Color(colors[a.id % colors.length]);
  }

  @override
  bool operator ==(Object other) =>
      other is BoardStyle &&
      grid == other.grid &&
      accessible == other.accessible &&
      skin == other.skin &&
      night == other.night;
  @override
  int get hashCode => Object.hash(grid, accessible, skin, night);
}

Path _softLine(List<Offset> points, double r) {
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  for (var i = 1; i < points.length - 1; i++) {
    final a = points[i - 1], b = points[i], c = points[i + 1];
    final d = b - a, e = c - b;
    if (_cross(d, e).abs() < .0001) {
      path.lineTo(b.dx, b.dy);
      continue;
    }
    final x = b - d * math.min(.5, r / d.distance);
    final y = b + e * math.min(.5, r / e.distance);
    path
      ..lineTo(x.dx, x.dy)
      ..quadraticBezierTo(b.dx, b.dy, y.dx, y.dy);
  }
  return path..lineTo(points.last.dx, points.last.dy);
}

void _head(Canvas c, Offset p, Offset dir, Color color, {double scale = 1}) {
  final d = dir * scale, n = Offset(-d.dy, d.dx);
  final a = p - d * .17 + n * .30, b = p + d * .34, e = p - d * .17 - n * .30;
  final path = Path()..addPolygon([a, b, e], true);
  c.drawPath(path, Paint()..color = color);
  c.drawPath(
    path,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = .065 * scale,
  );
}

/// Cache vector commands for only the current board. No bitmap textures or
/// extra frames are needed while idle, and zoom keeps the strokes sharp.
class FaceCache {
  (Position, BoardStyle)? _key;
  final _pictures = <(Face, bool), ui.Picture>{};

  void dispose() {
    for (final picture in _pictures.values) {
      picture.dispose();
    }
    _pictures.clear();
    _key = null;
  }
}

class CubePainter extends CustomPainter {
  CubePainter(
    this.state,
    this.orbit, {
    this.style = const BoardStyle(),
    this.selected,
    this.preview = false,
    this.highlight,
    this.moving,
    this.cache,
  });
  final FaceCache? cache;
  final Turn? moving;
  final Position state;
  final Orbit orbit;
  final BoardStyle style;
  final Play? selected, highlight;
  final bool preview;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final proj = Projection(state.puzzle.shape, size, orbit);
    final b = proj.bounds;
    final shadow = Rect.fromCenter(
      center: Offset(
        b.center.dx,
        math.min(b.bottom + size.height * .022, size.height - b.height * .0701),
      ),
      width: b.width * .93,
      height: b.height * .14,
    );
    if (b.bottom < size.height) {
      canvas.save();
      canvas.translate(shadow.center.dx, shadow.center.dy);
      canvas.scale(shadow.width / 2, shadow.height / 2);
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, 1, const [
            Color(0x55202959),
            Color(0x00202b50),
          ]),
      );
      canvas.restore();
    }
    if (style.glass) {
      // The far side supplies context only. Projection.pick rejects it.
      for (final plane in proj.faces.values) {
        if (proj.depth[plane.face.index] >= -.001) continue;
        canvas.save();
        plane.apply(canvas);
        canvas.drawRect(
          Rect.fromLTWH(0, 0, plane.w.toDouble(), plane.h.toDouble()),
          Paint()..color = const Color(0xffa7dbed),
        );
        _contents(canvas, plane, ghost: true);
        canvas.restore();
      }
    }
    for (final plane in proj.faces.values) {
      if (!proj.visible(plane.face)) continue;
      canvas.save();
      plane.apply(canvas);
      _face(canvas, plane, proj);
      _contents(canvas, plane);
      canvas.restore();
    }
    if (preview && selected != null) {
      final a = state.pieces[selected!.id];
      if (a != null) _preview(canvas, proj, state.trace(a, selected!.tip));
    }
  }

  void _contents(Canvas canvas, Plane plane, {bool ghost = false}) {
    void draw(Canvas target) {
      if (!ghost) _markers(target, plane);
      for (final arrow in state.pieces.values) {
        if (arrow.cells.first.side != plane.face &&
            arrow.cells.last.side != plane.face) {
          continue;
        }
        if (!ghost &&
            (moving?.flights.any((flight) => flight.arrow.id == arrow.id) ??
                false)) {
          continue;
        }
        _arrow(target, arrow, plane.face, ghost: ghost);
      }
    }

    final store = cache;
    if (store == null ||
        moving != null ||
        selected != null ||
        highlight != null) {
      draw(canvas);
      return;
    }
    final key = (state, style);
    if (store._key != key) {
      store.dispose();
      store._key = key;
    }
    final picture = store._pictures.putIfAbsent((plane.face, ghost), () {
      final recorder = ui.PictureRecorder();
      draw(Canvas(recorder));
      return recorder.endRecording();
    });
    canvas.drawPicture(picture);
  }

  void _face(Canvas canvas, Plane plane, Projection proj) {
    final w = plane.w.toDouble(), h = plane.h.toDouble();
    final rect = Rect.fromLTWH(0, 0, w, h);
    final n = proj.axes[plane.face.index];
    final shade = (.19 + .18 * n.dx + .25 * n.dy).clamp(.0, .56);
    final (lit, unlit, border) = style.material;
    final surface = Color.lerp(lit, unlit, shade)!;
    final rim = Color.lerp(surface, border, .62)!;
    final opacity = style.glass ? .80 : 1.0;
    final edge = RRect.fromRectAndRadius(
      rect.inflate(.006),
      const Radius.circular(.055),
    );
    if (style.glass) {
      canvas.drawRRect(
        edge.deflate(.03),
        Paint()
          ..color = rim
          ..style = PaintingStyle.stroke
          ..strokeWidth = .06,
      );
    } else {
      canvas.drawRRect(edge, Paint()..color = rim);
    }
    final tile = RRect.fromRectAndRadius(
      rect.deflate(.045),
      const Radius.circular(.11),
    );
    canvas.drawRRect(
      tile,
      Paint()
        ..shader = ui.Gradient.linear(
          plane.u.dy + plane.u.dx * .25 > 0 ? rect.topLeft : rect.topRight,
          plane.u.dy + plane.u.dx * .25 > 0
              ? rect.bottomRight
              : rect.bottomLeft,
          [
            Color.lerp(
              surface,
              Colors.white,
              style.dark ? .10 : .50,
            )!.withValues(alpha: opacity),
            surface.withValues(alpha: opacity),
            Color.lerp(surface, unlit, .13)!.withValues(alpha: opacity),
          ],
          const [0, .42, 1],
        ),
    );
    canvas.drawRRect(
      tile,
      Paint()
        ..color = style.dark ? const Color(0x75c4eaff) : const Color(0xccffffff)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .028,
    );
  }

  void _markers(Canvas canvas, Plane plane) {
    final puzzle = state.puzzle;
    final f = plane.face;
    final w = plane.w.toDouble(), h = plane.h.toDouble();
    if (style.grid) {
      final grid = Path();
      for (var x = 1.0; x < w; x++) {
        grid
          ..moveTo(x, .10)
          ..lineTo(x, h - .10);
      }
      for (var y = 1.0; y < h; y++) {
        grid
          ..moveTo(.10, y)
          ..lineTo(w - .10, y);
      }
      canvas.drawPath(
        grid,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = style.dark
              ? const Color(0x57afcbff)
              : const Color(0x44517099)
          ..strokeWidth = .027,
      );
    }
    final ink = Paint();
    for (final d in Dir.values) {
      if (!puzzle.wraps(f, d)) continue;
      final a = Offset(d == Dir.right ? w : 0, d == Dir.down ? h : 0);
      final b = a + (d.vertical ? Offset(w, 0) : Offset(0, h));
      final offset = _step(d) * .063;
      canvas.drawLine(
        a - offset,
        b - offset,
        ink
          ..strokeWidth = .16
          ..color = const Color(0xffbd6d0b),
      );
      canvas.drawLine(
        a - offset,
        b - offset,
        ink
          ..strokeWidth = .11
          ..color = const Color(0xffffd453),
      );
      for (var i = .5; i < (d.vertical ? w : h); i++) {
        final p = a + (d.vertical ? Offset(i, 0) : Offset(0, i));
        canvas.drawCircle(
          p - offset,
          .045,
          ink..color = const Color(0xff975113),
        );
      }
    }
    for (final c in state.stops) {
      if (c.side != f) continue;
      final p = _local(c);
      canvas.drawCircle(p, .35, ink..color = const Color(0xffdb3354));
      canvas.drawCircle(p, .245, ink..color = Colors.white);
      canvas.drawCircle(p, .145, ink..color = const Color(0xffdb3354));
    }
    for (final entry in puzzle.turns.entries) {
      if (entry.key.side != f) continue;
      final p = _local(entry.key);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: p, width: .76, height: .76),
          const Radius.circular(.18),
        ),
        ink..color = const Color(0xff146ac4),
      );
      _head(canvas, p, _step(entry.value), Colors.white, scale: .73);
    }
    if (state.snake.isNotEmpty && state.snake.first.side == f) {
      final loop = puzzle.patrol.map(_local).toList();
      canvas.drawPath(
        Path()..addPolygon(loop, true),
        Paint()
          ..color = const Color(0x998d649b)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .065,
      );
      if (moving == null || moving!.hit) {
        for (final (i, cell) in state.snake.indexed) {
          _bead(canvas, _local(cell), i);
        }
      }
    }
  }

  void _arrow(Canvas canvas, Arrow a, Face face, {bool ghost = false}) {
    final points = [
      for (final c in a.cells)
        if (c.side == face) _local(c),
    ];
    if (a.cells.first.side != face) {
      points.insert(
        0,
        points.first + _step(face.directionOf(a.cells.first.side)) * .5,
      );
    }
    if (a.cells.last.side != face) {
      points.add(points.last + _step(face.directionOf(a.cells.last.side)) * .5);
    }
    final active = !ghost && selected?.id == a.id;
    final hint = !ghost && highlight?.id == a.id;
    final color = active && preview && state.trace(a, selected!.tip).blocked
        ? const Color(0xffc02348)
        : ghost
        ? const Color(0xff2b7891)
        : style.ink(a);
    if (points.length == 1) {
      points.insert(0, points.first - _step(a.tips.first.$2) * .32);
    }
    final line = _softLine(points, .24);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (active || hint) {
      canvas.drawPath(
        line,
        ink
          ..strokeWidth = .54
          ..color = const Color(0xffffd345),
      );
      final tip = a.tips[(active ? selected : highlight)!.tip];
      if (tip.$1.side == face) {
        _head(
          canvas,
          _local(tip.$1),
          _step(tip.$2),
          const Color(0xffffd345),
          scale: 1.45,
        );
      }
    }
    canvas.drawPath(
      line.shift(const Offset(.015, .046)),
      ink
        ..strokeWidth = .243
        ..color = style.dark
            ? const Color(0x80081139)
            : const Color(0x4a203569),
    );
    canvas.drawPath(
      line,
      ink
        ..strokeWidth = .224
        ..color = color,
    );
    for (final (cell, dir) in a.tips) {
      if (cell.side != face) continue;
      _head(
        canvas,
        _local(cell) + const Offset(.015, .041),
        _step(dir),
        const Color(0x39203569),
      );
      _head(canvas, _local(cell), _step(dir), color);
    }
    final hit = state.lastHit;
    if (!ghost && hit != null && a.id == hit.id) {
      final (cell, dir) = a.tips[hit.tip];
      if (cell.side == face) {
        final p = _local(cell) - _step(dir) * .29;
        canvas.drawCircle(p, .24, Paint()..color = Colors.white);
        canvas.drawCircle(p, .20, Paint()..color = const Color(0xffcb2449));
        for (final dx in [-.086, .086]) {
          final offset = Offset(dx, .086);
          canvas.drawLine(
            p - offset,
            p + offset,
            ink
              ..color = Colors.white
              ..strokeWidth = .067,
          );
        }
      }
    }
    if (ghost || a.cells.first.side != face || (!a.relay && !a.gem)) return;
    void badge(Offset p, {required bool bolt}) {
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.drawCircle(
        Offset.zero,
        .23,
        Paint()..color = style.dark ? const Color(0xff233666) : color,
      );
      final path = Path()
        ..addPolygon(
          bolt
              ? const [
                  Offset(.075, -.185),
                  Offset(-.13, .026),
                  Offset(-.02, .026),
                  Offset(-.075, .185),
                  Offset(.13, -.026),
                  Offset(.02, -.026),
                ]
              : const [
                  Offset(0, -.17),
                  Offset(.14, 0),
                  Offset(0, .17),
                  Offset(-.14, 0),
                ],
          true,
        );
      canvas.drawPath(
        path,
        Paint()..color = bolt ? Colors.white : const Color(0xffffd34e),
      );
      canvas.restore();
    }

    final tail = _local(a.cells.first);
    if (a.relay) badge(tail, bolt: true);
    if (a.gem) {
      // Keep both symbols on a gem-bearing relay. Never cover a fork head.
      final marker = a.cells
          .where(
            (c) =>
                c.side == face &&
                (!a.relay || c != a.cells.first) &&
                !a.tips.any((t) => t.$1 == c),
          )
          .firstOrNull;
      final gem = marker != null
          ? _local(marker)
          : a.cells.length == 1
          ? tail - _step(a.tips.first.$2) * .34
          : Offset.lerp(tail, _local(a.cells[1]), .5)!;
      badge(gem, bolt: false);
    }
  }

  void _preview(Canvas canvas, Projection proj, Trace trace) {
    final points = <Offset>[];
    Cell? previous;
    for (final (c, _) in trace.route) {
      if (previous != null && previous.side != c.side) {
        points.add(proj.at(previous) + proj.vector(c.side) * .5);
      }
      points.add(proj.at(c));
      previous = c;
    }
    final (cell, dir) = trace.route.last;
    final end = points.last;
    if (trace.outcome == Outcome.escape) {
      points.add(end + proj.vector(cell.side.towards(dir)) * .58);
    }
    final color = trace.blocked
        ? const Color(0xffd22c47)
        : const Color(0xff00855b);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final path = _softLine(points, 4);
    canvas.drawPath(
      path,
      pen
        ..color = Colors.white
        ..strokeWidth = 6,
    );
    canvas.drawPath(
      path,
      pen
        ..color = color
        ..strokeWidth = 3,
    );
    canvas.drawCircle(points.last, 9, Paint()..color = color);
    canvas.drawCircle(
      points.last,
      9,
      pen
        ..color = Colors.white
        ..strokeWidth = 2,
    );
    if (trace.blocked) {
      for (final x in [-3.0, 3.0]) {
        final d = Offset(x, 3);
        canvas.drawLine(end - d, end + d, pen);
      }
    } else {
      final p = points.last;
      canvas.drawPath(
        Path()
          ..moveTo(p.dx - 4, p.dy)
          ..relativeLineTo(3, 3)
          ..relativeLineTo(5, -6),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(CubePainter old) =>
      old.state != state ||
      old.orbit != orbit ||
      old.style != style ||
      old.selected != selected ||
      old.preview != preview ||
      old.highlight != highlight ||
      old.moving != moving;
}

class BoardView extends StatefulWidget {
  const BoardView({
    super.key,
    required this.position,
    required this.onPlay,
    this.initial = const Orbit(),
    this.onOrbit,
    this.style = const BoardStyle(),
    this.sensitivity = 1,
    this.onPreview,
    this.onRotate,
    this.highlight,
  });
  final Position position;
  final ValueChanged<Play> onPlay;
  final ValueChanged<Orbit>? onOrbit;
  final void Function(Play? target, bool pinch)? onPreview;
  final VoidCallback? onRotate;
  final BoardStyle style;
  final Orbit initial;
  final double sensitivity;
  final Play? highlight;

  @override
  State<BoardView> createState() => BoardViewState();
}

class BoardViewState extends State<BoardView> with TickerProviderStateMixin {
  final _cache = FaceCache();
  Turn? _moving;
  late final AnimationController _effects = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _moving = null);
      }
    });
  late final AnimationController _camera = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  )..addListener(_panCamera);
  late Orbit _from, _to;

  void _panCamera() {
    final t = Curves.easeInOutCubic.transform(_camera.value);
    final yaw = (_to.yaw - _from.yaw + math.pi) % (2 * math.pi) - math.pi;
    setState(() {
      orbit = t == 1
          ? _to
          : Orbit(
              yaw: _from.yaw + t * yaw,
              pitch: ui.lerpDouble(_from.pitch, _to.pitch, t)!,
              zoom: ui.lerpDouble(_from.zoom, _to.zoom, t)!,
              pan: Offset.lerp(_from.pan, _to.pan, t)!,
            );
    });
  }

  void animate(Turn turn) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    setState(() => _moving = turn);
    _effects.duration = Duration(milliseconds: _FlightPainter.duration(turn));
    _effects.forward(from: 0);
  }

  late Orbit orbit = widget.initial;
  final _fingers = <int, Offset>{};
  final _touches = <int>{};
  Offset _origin = Offset.zero, _last = Offset.zero;
  bool _drag = false, _preview = false, _cancelled = false;
  Play? _press, _hint;
  Timer? _hold;

  Size get _size => context.size!;
  Projection get projection =>
      Projection(widget.position.puzzle.shape, _size, orbit);

  void reset() => _aim(const Orbit(), null);
  void cancelGesture() => setState(_clear);
  void focus(Play action) {
    final face = widget.position.pieces[action.id]!.tips[action.tip].$1.side;
    _aim(orbit.face(face), action);
  }

  void _aim(Orbit value, Play? hint) {
    _clear();
    _camera.stop();
    _from = orbit;
    _to = value;
    setState(() => _hint = hint);
    if (MediaQuery.disableAnimationsOf(context)) {
      orbit = value;
    } else {
      _camera.forward(from: 0);
    }
    widget.onOrbit?.call(value);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.pointerRouter.addGlobalRoute(_trackTouches);
  }

  // A second finger can land above the board or over a control. It cancels
  // the launch just like a pinch, even if only one pointer hit this widget.
  void _trackTouches(PointerEvent event) {
    if (event is PointerDownEvent) {
      _touches.add(event.pointer);
      if (_touches.length > 1 && _fingers.length == 1) {
        _cancelled = true;
        setState(_unselect);
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _touches.remove(event.pointer);
    }
  }

  @override
  void didUpdateWidget(BoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position != widget.position) {
      if (_moving?.after != widget.position) {
        _effects.stop();
        _moving = null;
      }
      _hint = null;
      _preview = false;
      _clear();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.pointerRouter.removeGlobalRoute(_trackTouches);
    _hold?.cancel();
    _camera.dispose();
    _effects.dispose();
    _cache.dispose();
    super.dispose();
  }

  void _unselect() {
    _hold?.cancel();
    _press = null;
    if (_preview) widget.onPreview?.call(null, false);
    _preview = false;
  }

  void _clear() {
    _fingers.clear();
    _unselect();
    _drag = false;
    _cancelled = false;
  }

  void _down(PointerDownEvent e) {
    if (_camera.isAnimating) {
      _camera.stop();
      widget.onOrbit?.call(orbit);
    }
    _fingers[e.pointer] = e.localPosition;
    if (_fingers.length > 1) {
      _cancelled = true;
      _hold?.cancel();
      if (_fingers.length == 2) {
        _press ??= projection.pick(
          widget.position,
          (_origin + e.localPosition) * .5,
        );
        if (_press != null) {
          setState(() => _preview = true);
          widget.onPreview?.call(_press, true);
        }
      }
      return;
    }
    _last = _origin = e.localPosition;
    _drag = _cancelled = false;
    setState(() => _press = projection.pick(widget.position, _origin));
    if (_press == null) return;
    _hold = Timer(const Duration(milliseconds: 340), () {
      if (!mounted || _press == null || _cancelled || _drag) return;
      setState(() => _preview = true);
      widget.onPreview?.call(_press, false);
    });
  }

  void _move(PointerMoveEvent e) {
    if (!_fingers.containsKey(e.pointer)) return;
    final p = e.localPosition;
    final old = _fingers[e.pointer]!;
    _fingers[e.pointer] = p;
    if (_fingers.length > 1) {
      if (_fingers.length != 2) return;
      final other = _fingers.entries
          .firstWhere((v) => v.key != e.pointer)
          .value;
      final dist = (old - other).distance;
      if (dist < 8) return;
      final zoom = (orbit.zoom * (p - other).distance / dist).clamp(.8, 3.0);
      final midpoint = (p + other) * .5 - _size.center(Offset.zero);
      final prev = (old + other) * .5 - _size.center(Offset.zero);
      final pan = Offset(
        orbit.pan.dx * _size.width,
        orbit.pan.dy * _size.height,
      );
      final shift = midpoint - (prev - pan) * (zoom / orbit.zoom);
      final limit = math.max(0.0, (zoom - 1) * .49);
      setState(() {
        orbit = Orbit(
          yaw: orbit.yaw,
          pitch: orbit.pitch,
          zoom: zoom,
          pan: Offset(
            (shift.dx / _size.width).clamp(-limit, limit),
            (shift.dy / _size.height).clamp(-limit, limit),
          ),
        );
      });
      return;
    }
    if (_cancelled) return;
    if (!_drag && (p - _origin).distance < (_preview ? 14 : 7)) return;
    if (_preview) {
      _cancelled = true;
      setState(_unselect);
      return;
    }
    _drag = true;
    final delta = p - _last;
    _last = p;
    setState(() {
      _unselect();
      orbit = orbit.drag(
        delta,
        widget.sensitivity * math.pi / _size.shortestSide,
      );
    });
  }

  void _up(PointerUpEvent e) {
    if (_fingers.remove(e.pointer) == null || _fingers.isNotEmpty) return;
    final target = _press;
    final tap =
        !_drag &&
        !_cancelled &&
        target != null &&
        _sameTarget(e.localPosition, target) &&
        (e.localPosition - _origin).distance < (_preview ? 14 : 7);
    if (_drag || _cancelled) widget.onOrbit?.call(orbit);
    if (_drag) widget.onRotate?.call();
    // The tutorial can only accept a hold that is still active at release.
    // End the preview after dispatch, so a cancelled hold cannot authorize
    // a later tap.
    if (tap) widget.onPlay(target);
    setState(_clear);
  }

  bool _sameTarget(Offset point, Play target) {
    if ((point - _origin).distance < 2) return true;
    final hit = projection.pick(widget.position, point);
    return hit == null
        ? !_preview
        : hit.id == target.id && hit.tip == target.tip;
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: (_) => setState(_clear),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: CubePainter(
                widget.position,
                orbit,
                style: widget.style,
                selected: _press,
                preview: _preview,
                highlight: widget.highlight ?? _hint,
                moving: _moving,
                cache: _cache,
              ),
              size: Size.infinite,
            ),
          ),
          if (_moving != null)
            IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _FlightPainter(
                    _moving!,
                    orbit,
                    widget.style,
                    _effects,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// An unfolded strip keeps the entire selected path visible even at 3x zoom.
/// It occupies the tool area, never the board or the pointer's hit region.
class RouteStrip extends StatelessWidget {
  const RouteStrip(
    this.position,
    this.target, {
    super.key,
    required this.vertical,
  });
  final Position position;
  final Play target;
  final bool vertical;
  @override
  Widget build(BuildContext context) {
    final arrow = position.pieces[target.id]!;
    final trace = position.trace(arrow, target.tip);
    final body = target.tip == 1 ? arrow.cells.reversed : arrow.cells;
    final faces = {
      for (final c in body) c.side,
      for (final t in trace.route) t.$1.side,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xf41b3764),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Flex(
          direction: vertical ? Axis.vertical : Axis.horizontal,
          children: [
            for (final f in faces)
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _MapPainter(
                          position,
                          arrow,
                          target.tip,
                          trace,
                          f,
                        ),
                      ),
                    ),
                    const SizedBox(height: 1),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        f.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          fontSize: 11,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.state, this.arrow, this.tip, this.trace, this.face);
  final Position state;
  final Arrow arrow;
  final int tip;
  final Trace trace;
  final Face face;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = state.puzzle.shape;
    final w = shape.cols(face).toDouble(), h = shape.rows(face).toDouble();
    // Fit the whole path on this face plus a band of neighboring cells.
    // A short segment on a ten-cell face remains legible on a small phone.
    final path = [
      for (final c in arrow.cells)
        if (c.side == face) _local(c),
      for (final (c, _) in trace.route)
        if (c.side == face) _local(c),
    ];
    final x0 = path.map((p) => p.dx).reduce(math.min);
    final x1 = path.map((p) => p.dx).reduce(math.max);
    final y0 = path.map((p) => p.dy).reduce(math.min);
    final y1 = path.map((p) => p.dy).reduce(math.max);
    final width = math.min(w, math.max(4.0, x1 - x0 + 3));
    final height = math.min(h, math.max(4.0, y1 - y0 + 3));
    final x = ((x0 + x1 - width) / 2).clamp(0.0, w - width);
    final y = ((y0 + y1 - height) / 2).clamp(0.0, h - height);
    final scale = math.min(size.width / width, size.height / height);
    canvas.save();
    canvas.translate(
      (size.width - width * scale) / 2,
      (size.height - height * scale) / 2,
    );
    canvas.scale(scale);
    canvas.translate(-x, -y);
    final pen = Paint();
    final tile = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, width, height),
      const Radius.circular(.25),
    );
    canvas.clipRRect(tile);
    canvas.drawColor(Colors.white, BlendMode.srcOver);
    for (final entry in state.occupied.entries) {
      final c = entry.key;
      if (c.side != face || entry.value == arrow.id) continue;
      canvas.drawRect(
        Rect.fromCenter(center: _local(c), width: .79, height: .79),
        pen..color = const Color(0xffcbd9e9),
      );
    }
    for (final cell in state.snake) {
      if (cell.side == face) {
        canvas.drawCircle(
          _local(cell),
          .39,
          pen..color = const Color(0xffad4daa),
        );
      }
    }
    final blocked = trace.blocked;
    final color = blocked ? const Color(0xffc1274c) : const Color(0xff00845b);
    void draw(List<Cell> cells, Color ink, double width, {Dir? exit}) {
      final line = <Offset>[];
      void flush() {
        if (line.isEmpty) return;
        if (line.length == 1) {
          canvas.drawCircle(
            line.first,
            width / 2,
            pen
              ..color = ink
              ..style = PaintingStyle.fill,
          );
        } else {
          canvas.drawPath(
            _softLine(line, .18),
            pen
              ..strokeWidth = width
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..color = ink,
          );
        }
        line.clear();
      }

      for (final (i, c) in cells.indexed) {
        if (c.side != face) continue;
        final p = _local(c);
        if (i > 0 && cells[i - 1].side != face) {
          line.add(p + _step(face.directionOf(cells[i - 1].side)) * .5);
        }
        line.add(p);
        if (i + 1 < cells.length && cells[i + 1].side != face) {
          line.add(p + _step(face.directionOf(cells[i + 1].side)) * .5);
          flush();
        }
        if (i == cells.length - 1 && exit != null) {
          line.add(p + _step(exit) * .45);
        }
      }
      flush();
    }

    draw(arrow.cells, const Color(0xff2042af), .42);
    draw(
      [for (final t in trace.route) t.$1],
      color,
      .30,
      exit: trace.outcome == Outcome.escape ? trace.route.last.$2 : null,
    );
    final (head, dir) = arrow.tips[tip];
    if (head.side == face) {
      _head(
        canvas,
        _local(head),
        _step(dir),
        const Color(0xff102667),
        scale: 1.32,
      );
    }
    final last = trace.route.last.$1;
    if (last.side == face && trace.outcome != Outcome.escape) {
      final p = _local(last);
      pen
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = .25;
      if (blocked) {
        for (final dx in [-.32, .32]) {
          final delta = Offset(dx, .32);
          canvas.drawLine(p - delta, p + delta, pen);
        }
      } else {
        canvas.drawCircle(p, .32, pen);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.arrow != arrow ||
      old.tip != tip ||
      old.face != face ||
      old.state != state;
}
