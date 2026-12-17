/// Surface topology and game rules. This file has no Flutter dependencies.
enum Face {
  front,
  right,
  back,
  left,
  top,
  bottom;

  Face get opposite => const [back, left, front, right, bottom, top][index];
  Face get east => const [right, back, left, front, right, right][index];
  Face get south => const [bottom, bottom, bottom, bottom, front, back][index];

  Face towards(Dir dir) => switch (dir) {
    Dir.up => south.opposite,
    Dir.right => east,
    Dir.down => south,
    Dir.left => east.opposite,
  };

  Dir directionOf(Face normal) =>
      Dir.values.firstWhere((dir) => towards(dir) == normal);
}

enum Dir {
  up(0, -1),
  right(1, 0),
  down(0, 1),
  left(-1, 0);

  const Dir(this.dx, this.dy);
  final int dx, dy;
  Dir turn(int quarters) => values[(index + quarters) % 4];
  Dir get opposite => turn(2);
  bool get vertical => dx == 0;
}

typedef Cell = (Face, int, int);
typedef Tip = (Cell, Dir);
typedef Edge = (Face, Dir);

extension Coordinates on Cell {
  Face get side => $1;
  int get x => $2;
  int get y => $3;
  Cell step(Dir d) => (side, x + d.dx, y + d.dy);
}

/// Integer dimensions let the exact same topology represent a cube or a prism.
class Shape {
  const Shape(this.width, this.height, this.depth);
  const Shape.cube(int n) : this(n, n, n);
  final int width, height, depth;
  int span(Face face) => switch (face) {
    Face.front || Face.back => depth,
    Face.right || Face.left => width,
    Face.top || Face.bottom => height,
  };
  int cols(Face face) => span(face.east);
  int rows(Face face) => span(face.south);
  bool contains(Cell c) =>
      c.x >= 0 && c.y >= 0 && c.x < cols(c.side) && c.y < rows(c.side);

  /// At an edge, the old face normal becomes the reverse travel direction.
  /// Reverse the edge coordinate if the two local axes point opposite ways.
  Tip across(Cell c, Dir dir) {
    final old = c.side;
    final face = old.towards(dir);
    final next = face.directionOf(old.opposite);
    final a = dir.vertical ? old.east : old.south;
    final b = next.vertical ? face.east : face.south;
    final t = dir.vertical ? c.x : c.y;
    final k = a == b ? t : span(a) - 1 - t;
    final x = next.vertical ? k : (next.dx > 0 ? 0 : cols(face) - 1);
    final y = !next.vertical ? k : (next.dy > 0 ? 0 : rows(face) - 1);
    return ((face, x, y), next);
  }
}

class Arrow {
  const Arrow(
    this.id,
    this.cells,
    this.tips, {
    this.relay = false,
    this.gem = false,
  });
  final int id;
  final List<Cell> cells;
  final List<Tip> tips;
  final bool relay, gem;

  factory Arrow.line(
    int id,
    List<Cell> path,
    Dir dir, {
    bool relay = false,
    bool gem = false,
  }) => Arrow(id, path, [(path.last, dir)], relay: relay, gem: gem);
}

class Puzzle {
  const Puzzle(
    this.shape,
    this.arrows, {
    this.seams = const {},
    this.turns = const {},
    this.stops = const {},
    this.patrol = const [],
    this.hearts = 3,
  });
  final Shape shape;
  final List<Arrow> arrows;
  final Set<Edge> seams;
  final Map<Cell, Dir> turns;
  final Set<Cell> stops;
  final List<Cell> patrol;
  final int hearts;

  bool wraps(Face f, Dir d) {
    if (seams.isEmpty) return false;
    final next = f.towards(d);
    return seams.contains((f, d)) ||
        seams.contains((next, next.directionOf(f)));
  }

  Position start() =>
      Position._(this, {for (final a in arrows) a.id: a}, stops, 0, hearts, 0);
}

enum Outcome { escape, block, park, cut }

class Trace {
  const Trace(this.route, this.outcome, {this.blocker});
  final List<Tip> route; // Includes the head and the first obstacle, if any.
  final Outcome outcome;
  final int? blocker;
  bool get blocked => outcome == Outcome.block;
}

class Play {
  const Play(this.id, [this.tip = 0, this.cut = false]);
  const Play.wait() : this(-1);
  final int id, tip;
  final bool cut;
  bool get waiting => id == -1;
}

typedef Flight = ({Arrow arrow, int tip, Trace trace});

class Turn {
  const Turn(this.after, this.flights);
  final Position after;
  final List<Flight> flights;
  bool get hit => flights.isNotEmpty && flights.first.trace.blocked;
}

/// A snapshot is never mutated by play(). Undo restores the previous snapshot.
class Position {
  Position._(
    this.puzzle,
    this.pieces,
    this.stops,
    this.phase,
    this.hearts,
    this.moves, [
    this.lastHit,
  ]);
  final Puzzle puzzle;
  final Map<int, Arrow> pieces;
  final Set<Cell> stops;
  final int phase, hearts, moves;
  final Play? lastHit;
  bool get won => pieces.isEmpty;
  bool get lost => !won && hearts <= 0;
  late final Map<Cell, int> occupied = {
    for (final a in pieces.values)
      for (final c in a.cells) c: a.id,
  };
  late final List<Cell> snake = [
    if (puzzle.patrol.isNotEmpty)
      for (var i = 0; i < 3; i++)
        puzzle.patrol[(phase - i) % puzzle.patrol.length],
  ];

  Position _copy({
    Map<int, Arrow>? pieces,
    Set<Cell>? stops,
    int? phase,
    int? hearts,
    int? moves,
    Play? lastHit,
  }) => Position._(
    puzzle,
    pieces ?? this.pieces,
    stops ?? this.stops,
    phase ?? this.phase,
    hearts ?? this.hearts,
    moves ?? this.moves,
    lastHit,
  );

  Position refill() => _copy(hearts: puzzle.hearts);

  Trace trace(Arrow arrow, [int tip = 0]) {
    var (cell, dir) = arrow.tips[tip];
    final route = [(cell, dir)];
    // Only a seam or a turn can create a cycle.
    final seen = <Tip>{};
    while (true) {
      final step = cell.step(dir);
      if (puzzle.shape.contains(step)) {
        cell = step;
      } else {
        if (!puzzle.wraps(cell.side, dir)) return Trace(route, Outcome.escape);
        (cell, dir) = puzzle.shape.across(cell, dir);
      }
      final blocker = occupied[cell];
      if (blocker != null || snake.contains(cell)) {
        route.add((cell, dir));
        return Trace(route, Outcome.block, blocker: blocker);
      }
      dir = puzzle.turns[cell] ?? dir;
      route.add((cell, dir));
      if (stops.contains(cell)) return Trace(route, Outcome.park);
      if (!seen.add((cell, dir))) return Trace(route, Outcome.block);
    }
  }

  Position _advance() => puzzle.patrol.isEmpty
      ? this
      : _copy(phase: (phase + 1) % puzzle.patrol.length);

  Turn play(Play action) {
    if (won || lost) throw StateError('The game has ended.');
    if (action.waiting) {
      if (puzzle.patrol.isEmpty) throw StateError('There is no patrol.');
      return Turn(_advance(), const []);
    }
    final arrow = pieces[action.id];
    if (arrow == null || action.tip < 0 || action.tip >= arrow.tips.length) {
      throw ArgumentError('Invalid arrow or tip.');
    }
    final trace = action.cut
        ? Trace([arrow.tips[action.tip]], Outcome.cut)
        : this.trace(arrow, action.tip);
    final flights = <Flight>[(arrow: arrow, tip: action.tip, trace: trace)];
    var state = _copy(moves: moves + 1);
    if (trace.blocked) {
      return Turn(state._copy(hearts: hearts - 1, lastHit: action), flights);
    }

    // A relay fires only if this turn removed its actual blocker. An unrelated
    // move, a wait, or a change in patrol position cannot set it off.
    var before = this;
    for (var i = 0; i < flights.length; i++) {
      final flight = flights[i];
      final id = flight.arrow.id;
      final next = Map.of(state.pieces)..remove(id);
      if (flight.trace.outcome == Outcome.park) {
        final (cell, dir) = flight.trace.route.last;
        next[id] = Arrow.line(id, [cell], dir, gem: flight.arrow.gem);
        state = state._copy(stops: Set.of(state.stops)..remove(cell));
      }
      state = state._copy(pieces: next);
      for (final other in next.values) {
        if (!other.relay || flights.any((f) => f.arrow.id == other.id)) {
          continue;
        }
        if (before.trace(other).blocker != id) continue;
        final open = state.trace(other);
        if (open.outcome == Outcome.escape) {
          flights.add((arrow: other, tip: 0, trace: open));
        }
      }
      before = state;
    }
    return Turn(state._advance(), flights);
  }
}

/// A hand-drawn introduction. The front arrow at the top opens the path below.
Puzzle firstBoard() {
  const f = Face.front, r = Face.right, b = Face.back, l = Face.left;
  const t = Face.top, u = Face.bottom;
  return Puzzle(const Shape.cube(4), [
    Arrow.line(0, [(f, 0, 1), (f, 0, 0), (f, 1, 0), (f, 2, 0)], Dir.right),
    Arrow.line(1, [
      (f, 3, 3),
      (f, 2, 3),
      (f, 2, 2),
      (f, 1, 2),
      (f, 1, 1),
    ], Dir.up),
    Arrow.line(
      2,
      [(r, 0, 0), (r, 1, 0), (r, 1, 1), (r, 2, 1), (r, 2, 2), (r, 3, 2)],
      Dir.right,
      gem: true,
    ),
    Arrow.line(3, [(r, 0, 2), (r, 0, 3), (r, 1, 3)], Dir.right),
    Arrow.line(4, [
      (t, 0, 0),
      (t, 0, 1),
      (t, 1, 1),
      (t, 1, 2),
      (t, 1, 3),
    ], Dir.down),
    Arrow.line(5, [
      (t, 2, 3),
      (t, 3, 3),
      (t, 3, 2),
      (t, 3, 1),
      (t, 2, 1),
    ], Dir.left),
    Arrow.line(6, [(b, 0, 1), (b, 1, 1), (b, 1, 2), (b, 1, 3)], Dir.down),
    Arrow.line(7, [
      (l, 3, 3),
      (l, 2, 3),
      (l, 2, 2),
      (l, 2, 1),
      (l, 1, 1),
      (l, 0, 1),
    ], Dir.left),
    Arrow.line(8, [
      (u, 0, 0),
      (u, 0, 1),
      (u, 1, 1),
      (u, 2, 1),
      (u, 2, 2),
    ], Dir.down),
  ]);
}
