import 'dart:math' as math;

import 'game.dart';

const campaignLength = 200;

/// A stable PRNG keeps boards independent of the installed Dart SDK.
class _Dice {
  _Dice(int seed) : value = (seed & 0xffffffff) | 1;
  int value;
  int next(int limit) {
    var x = value;
    x ^= (x << 13) & 0xffffffff;
    x ^= x >> 17;
    value = x ^ ((x << 5) & 0xffffffff);
    return value % limit;
  }

  T pick<T>(List<T> list) => list[next(list.length)];
  bool chance(int percent) => next(100) < percent;
}

int dayKey(DateTime date) => date.year * 10000 + date.month * 100 + date.day;

enum Mode { campaign, timed, limited, daily, endless }

/// The save stores this recipe plus a short action log. Generation never reads
/// wall time. The caller captures the local date once when a daily run starts.
class Recipe {
  const Recipe(this.mode, this.number);
  final Mode mode;
  final int number;

  int get stage => switch (mode) {
    Mode.campaign => number.clamp(1, campaignLength),
    Mode.daily => 30 + (number * 1777 % 80),
    Mode.timed ||
    Mode.limited => (8 + (number - 1) * 3).clamp(1, campaignLength),
    Mode.endless => (3 + (number - 1) * 2).clamp(1, campaignLength),
  };
  int get seed => number * 374761393 + (mode.index + 4) * 668265263;
  int get hearts => mode == Mode.campaign && number % 100 == 0
      ? 1
      : stage >= 40 && stage % 20 == 0
      ? 2
      : 3;
  String get difficulty => stage >= 141 || stage % 20 == 0
      ? 'Master'
      : stage >= 61 || stage % 10 == 0
      ? 'Expert'
      : 'Hard';

  /// Use the original layout only to replay an existing saved run.
  Puzzle build({bool legacy = false}) {
    if (legacy && mode == Mode.campaign && number == 1) return firstBoard();
    for (var attempt = 0; attempt < 8; attempt++) {
      final p = _generate(
        stage,
        _Dice(seed + attempt * 2654435761),
        hearts,
        legacy,
      );
      if (p != null && solve(p.start()) != null) return p;
    }
    // A date or endless round can supply an unbounded set of seeds. If all
    // eight candidates miss a required feature, use the verified board of
    // the same difficulty. Keep campaign failures visible in the verifier.
    if (mode != Mode.campaign) {
      return Recipe(Mode.campaign, stage).build(legacy: legacy);
    }
    throw StateError('Generation failed for ${mode.name} $number.');
  }
}

/// A ray is a possible exit from a head. It becomes available as soon as the
/// cells ahead have been carved. The body grows backward into unclaimed cells.
class _Ray {
  _Ray(this.tip, this.ahead, this.special);
  final Tip tip;
  final List<Cell> ahead;
  final int special;
}

Puzzle? _generate(int level, _Dice dice, int hearts, bool legacy) {
  final n = legacy
      ? switch (level) {
          <= 6 => 4,
          <= 23 => 5,
          <= 53 => 6,
          <= 88 => 7,
          <= 128 => 8,
          <= 165 => 9,
          _ => 10,
        }
      : switch (level) {
          <= 36 => 7,
          <= 86 => 8,
          <= 140 => 9,
          _ => 10,
        };
  final prism = level >= 51 && (level == 51 || level % 5 == 3);
  final shape = !prism
      ? Shape.cube(n)
      : legacy
      ? Shape(n + 1, n - 1, n - 2)
      : Shape(n + 1, n, n - 1);
  final seams = <Edge>{};
  final turns = <Cell, Dir>{};
  final stops = <Cell>{};
  final patrol = <Cell>[];
  final boost = level % 20 == 0 ? 2 : (level % 10 == 0 ? 1 : 0);
  final home = level <= 21 || const {31, 41, 81}.contains(level)
      ? Face.front
      : dice.pick(Face.values);
  final ring = [
    home,
    home.east,
    home.opposite,
    home.east.opposite,
    home.south,
    home.south.opposite,
  ];

  if (level >= 21) {
    seams.add((home, Dir.right));
    if (level >= 70 && level % 3 != 0) {
      seams.add((ring[1], ring[1].directionOf(ring[2])));
    }
    if (level >= 131 && level.isEven) {
      seams.add((ring[4], ring[4].directionOf(home)));
    }
  }
  if (level >= 31 && (level == 31 || level % 4 != 0)) {
    final f = level == 31 ? Face.front : ring[3];
    // Both sides of this corner are open. A parked piece always has an exit.
    stops.add((f, 0, 0));
  }
  if (level >= 41 && level % 3 != 0) {
    final f = level == 41 ? Face.front : ring[5];
    final exit = level == 41 ? Dir.up : dice.pick(Dir.values);
    final inset = level == 41 ? 0 : dice.next(3);
    final w = shape.cols(f), h = shape.rows(f);
    turns[(
          f,
          exit.vertical
              ? w ~/ 2
              : exit.dx > 0
              ? w - 1 - inset
              : inset,
          !exit.vertical
              ? h ~/ 2
              : exit.dy > 0
              ? h - 1 - inset
              : inset,
        )] =
        exit;
  }
  if (level >= 81 && (level == 81 || level % 3 != 1)) {
    final f = level == 81 ? Face.front : ring[2];
    final x = shape.cols(f) ~/ 2 - 1, y = shape.rows(f) ~/ 2 - 1;
    patrol.addAll([
      (f, x, y),
      (f, x + 1, y),
      (f, x + 2, y),
      (f, x + 2, y + 1),
      (f, x + 1, y + 1),
      (f, x, y + 1),
    ]);
  }
  final empty = Puzzle(shape, const [], seams: seams, turns: turns).start();
  final free =
      <Cell>{
          for (final f in Face.values)
            for (var y = 0; y < shape.rows(f); y++)
              for (var x = 0; x < shape.cols(f); x++) (f, x, y),
        }
        ..removeAll(stops)
        ..removeAll(turns.keys)
        ..removeAll(patrol);
  final turnFaces = turns.keys.map((cell) => cell.side).toSet();
  final rays = {for (final f in Face.values) f: <_Ray>[]};
  for (final c in free) {
    for (final d in Dir.values) {
      if (!free.contains(c.step(d.opposite))) continue;
      final List<Cell> ahead;
      // Only a turn or a seam can change a straight exit on the empty board.
      if (!turnFaces.contains(c.side) && !empty.puzzle.wraps(c.side, d)) {
        ahead = [for (var v = c.step(d); shape.contains(v); v = v.step(d)) v];
      } else {
        final trace = empty.trace(Arrow.line(0, [c], d));
        if (trace.blocked) continue;
        ahead = [
          for (var i = 1; i < trace.route.length; i++) trace.route[i].$1,
        ];
        if (ahead.contains(c)) continue;
      }
      var special = 0;
      if (ahead.any((v) => v.side != c.side)) special |= 1;
      if (ahead.any(stops.contains)) special |= 2;
      if (ahead.any((t) => turns.containsKey(t) && turns[t] != d)) special |= 4;
      if (patrol.isNotEmpty && ahead.any(patrol.contains)) {
        // At least one phase of the patrol must leave this lane clear.
        if (!_canPass(ahead, patrol)) continue;
        special |= 8;
      }
      rays[c.side]!.add(_Ray((c, d), ahead, special));
    }
  }

  final target = <Face, int>{};
  final filled = <Face, int>{};
  final depth = <Cell, int>{};
  final density = legacy
      ? (.52 + .00155 * level + .04 * boost + .018 * (level % 5)).clamp(
          .54,
          .92,
        )
      : (.79 + .00075 * level + .02 * boost + .004 * (level % 5)).clamp(
          .79,
          .96,
        );
  for (final f in Face.values) {
    filled[f] = 0;
    target[f] = (shape.rows(f) * shape.cols(f) * density).round();
  }
  final arrows = <Arrow>[];
  var specialUsed = 0;
  var relayCount = 0;
  final maxLength = legacy
      ? 5 + (level / 26).ceil() + boost
      : 10 + level ~/ 120;
  final depthWeight = legacy ? 35 + level ~/ 3 : 125 + level ~/ 3;
  final bendChance = legacy ? 54 + level ~/ 7 : 74 + level ~/ 11;
  final faces = List.of(Face.values);
  while (faces.isNotEmpty) {
    final f = dice.pick(faces);
    final options = rays[f]!;
    final remaining = target[f]! - filled[f]!;
    if (remaining < 2) {
      faces.remove(f);
      continue;
    }
    options.removeWhere(
      (r) =>
          !free.contains(r.tip.$1) ||
          !free.contains(r.tip.$1.step(r.tip.$2.opposite)),
    );
    var best = -1;
    var bestDepth = 0;
    _Ray? ray;
    for (final r in options) {
      if (r.ahead.any(free.contains)) continue;
      var step = 0;
      for (final c in r.ahead) {
        step = math.max(step, depth[c] ?? 0);
      }
      // In the second half of a face, extend a dependency chain instead
      // of filling leftover gaps with pieces that can leave immediately.
      if (!legacy &&
          step == 0 &&
          r.special == 0 &&
          remaining < target[f]! ~/ 2) {
        continue;
      }
      final bonus = (r.special & ~specialUsed) != 0 ? 10000 : 0;
      final score =
          bonus +
          dice.next(110) +
          step * depthWeight +
          math.min(5, r.ahead.length) * 7;
      if (score > best) {
        best = score;
        ray = r;
        bestDepth = step;
      }
    }
    if (ray == null) {
      if (options.isEmpty) {
        faces.remove(f);
        continue;
      }
      // Carve a small gap if all the remaining heads face an uncut cell.
      // Only carve on this face. This cannot occupy another piece's route.
      final holes = <Cell>{
        for (final r in options)
          for (final c in r.ahead)
            if (c.side == f && free.contains(c)) c,
      };
      if (holes.isEmpty) {
        faces.remove(f);
        continue;
      }
      free.remove(dice.pick(holes.toList()));
      continue;
    }
    specialUsed |= ray.special;
    final (head, dir) = ray.tip;
    var back = dir.opposite;
    final body = [head, head.step(back)];
    free.removeAll(body);
    final length = math.min(remaining, 3 + dice.next(maxLength - 2));
    while (body.length < length) {
      final here = body.last;
      final choices = [
        for (final d in Dir.values)
          if (free.contains(here.step(d))) d,
      ];
      if (choices.isEmpty) break;
      if (choices.length > 1 && choices.contains(back)) {
        if (dice.chance(bendChance)) {
          choices.remove(back);
        } else {
          choices
            ..clear()
            ..add(back);
        }
      }
      back = dice.pick(choices);
      body.add(here.step(back));
      free.remove(body.last);
    }
    final cells = body.reversed.toList();
    for (final c in cells) {
      depth[c] = bestDepth + 1;
    }
    filled[f] = filled[f]! + cells.length;
    final relay =
        level >= 13 &&
        bestDepth > 0 &&
        ray.special == 0 &&
        (relayCount == 0 || dice.chance(legacy ? 13 : 8));
    if (relay) relayCount++;
    arrows.add(Arrow.line(arrows.length, cells, dir, relay: relay));
  }
  if (filled.values.any((x) => x < 2)) return null;

  // Merge two already removable bodies across a seam. Removing the later
  // body's cells earlier can only open lanes. The first head stays unchanged.
  if (level >= 25) _joinTails(arrows, shape, level >= 100 ? 3 : 1);

  // IDs determine colors and gem positions. Hide the reverse-carving order.
  if (!legacy) {
    for (var i = arrows.length - 1; i > 0; i--) {
      final j = dice.next(i + 1);
      final temp = arrows[j];
      arrows[j] = arrows[i];
      arrows[i] = temp;
    }
  }

  var hasDouble = false, hasFork = false;
  final result = <Arrow>[];
  for (final (index, a) in arrows.indexed) {
    final tips = List.of(a.tips);
    final cells = a.cells;
    if (level >= 7 &&
        !a.relay &&
        cells.length >= 3 &&
        (!hasDouble || (level >= 61 && !hasFork) || dice.chance(14))) {
      final tail = cells.first;
      bool usable(Cell cell, Dir dir) {
        final trace = empty.trace(Arrow.line(0, [cell], dir));
        final ahead = trace.route.skip(1).map((t) => t.$1).toList();
        // An extra head should offer a second route without bypassing the
        // entire chain through a free exit at the edge.
        final needed = math.max(1, depth[cells.last]! - 1);
        return (legacy || ahead.any((v) => (depth[v] ?? 0) >= needed)) &&
            !trace.blocked &&
            !ahead.any(cells.contains) &&
            (patrol.isEmpty || _canPass(ahead, patrol));
      }

      final rear = Dir.values.where(
        (d) => tail.step(d.opposite) == cells[1] && usable(tail, d),
      );
      if (rear.isNotEmpty) {
        tips.add((tail, rear.first));
        if (level >= 61 && hasDouble && (!hasFork || dice.chance(28))) {
          for (var i = 1; i < cells.length - 1; i++) {
            final c = cells[i];
            final exits = [
              for (final d in Dir.values)
                if (usable(c, d) &&
                    c.side == cells[i - 1].side &&
                    c.side == cells[i + 1].side)
                  d,
            ];
            if (exits.isNotEmpty) {
              tips.add((c, dice.pick(exits)));
              hasFork = true;
              break;
            }
          }
        }
        hasDouble = true;
      }
    }
    result.add(
      Arrow(
        index,
        cells,
        tips,
        relay: a.relay,
        gem: index == 2 || index % 16 == 11,
      ),
    );
  }
  // Drop markers that no head could ever reach, even on a cleared board.
  final crossed = <Edge>{};
  final touched = <Cell>{};
  final redirected = <Cell>{};
  for (final a in result) {
    for (var i = 0; i < a.tips.length; i++) {
      final route = empty.trace(a, i).route;
      for (var j = 1; j < route.length; j++) {
        final (prev, d) = route[j - 1];
        final (c, next) = route[j];
        touched.add(c);
        if (c.side != prev.side) {
          crossed.add((prev.side, d));
          crossed.add((c.side, next.opposite));
        } else if (d != next) {
          redirected.add(c);
        }
      }
    }
  }
  seams.retainAll(crossed);
  turns.removeWhere((c, _) => !redirected.contains(c));
  stops.retainAll(touched);
  if (!patrol.any(touched.contains)) patrol.clear();
  if (level == 21 && seams.isEmpty ||
      level == 31 && stops.isEmpty ||
      level == 41 && turns.isEmpty ||
      level == 81 && patrol.isEmpty) {
    return null;
  }
  return Puzzle(
    shape,
    result,
    seams: seams,
    stops: stops,
    turns: turns,
    patrol: patrol,
    hearts: hearts,
  );
}

bool _canPass(List<Cell> ahead, List<Cell> patrol) {
  for (var i = 0; i < patrol.length; i++) {
    var clear = true;
    for (var j = 0; j < 3; j++) {
      if (ahead.contains(patrol[(i + j) % patrol.length])) {
        clear = false;
        break;
      }
    }
    if (clear) return true;
  }
  return false;
}

void _joinTails(List<Arrow> arrows, Shape shape, int count) {
  for (var i = 0; i < arrows.length - 1 && count > 0; i++) {
    final a = arrows[i];
    if (a.relay) continue;
    final tail = a.cells.first;
    for (final d in Dir.values) {
      if (shape.contains(tail.step(d))) continue;
      final across = shape.across(tail, d).$1;
      final j = arrows.indexWhere(
        (b) => !b.relay && (b.cells.first == across || b.cells.last == across),
        i + 1,
      );
      if (j < 0) continue;
      final b = arrows.removeAt(j);
      arrows[i] = Arrow.line(a.id, [
        ...b.cells.first == across ? b.cells.reversed : b.cells,
        ...a.cells,
      ], a.tips.first.$2);
      count--;
      break;
    }
  }
}

/// Generated stops are at an open corner. A parked arrow can always leave.
/// Other successful launches remove occupied cells. Waiting has no move cost.
/// For this monotone rule set the first safe exit is sufficient.
Play? hint(Position state) {
  if (state.won || state.lost) return null;
  for (final a in state.pieces.values) {
    for (var i = 0; i < a.tips.length; i++) {
      if (!state.trace(a, i).blocked) return Play(a.id, i);
    }
  }
  return state.snake.isEmpty ? null : const Play.wait();
}

List<Play>? solve(Position state) {
  final steps = <Play>[];
  var waits = 0;
  while (!state.won) {
    final choice = hint(state);
    if (choice == null) return null;
    if (choice.waiting) {
      waits++;
      if (waits >= state.puzzle.patrol.length) return null;
    } else {
      waits = 0;
    }
    steps.add(choice);
    state = state.play(choice).after;
  }
  return steps;
}
