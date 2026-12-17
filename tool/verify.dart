import 'dart:io';
import 'dart:math' as math;

import 'package:flitfold/game.dart';
import 'package:flitfold/levels.dart';

/// Counts ordered waves of playable heads, ignoring the moving patrol.
/// Full verification below uses all rules, including the actual patrol.
int layers(Puzzle p) {
  final bare = Puzzle(
    p.shape,
    p.arrows,
    seams: p.seams,
    turns: p.turns,
    stops: p.stops,
  );
  var s = bare.start();
  var rounds = 0;
  while (!s.won) {
    final moves = <Play>[];
    for (final a in s.pieces.values) {
      for (var i = 0; i < a.tips.length; i++) {
        if (!s.trace(a, i).blocked) {
          moves.add(Play(a.id, i));
          break;
        }
      }
    }
    if (moves.isEmpty) throw StateError('Cycle');
    for (final m in moves) {
      if (!s.pieces.containsKey(m.id) ||
          s.trace(s.pieces[m.id]!, m.tip).blocked) {
        continue;
      }
      s = s.play(m).after;
    }
    rounds++;
  }
  return rounds;
}

String fingerprint(Puzzle p) => [
  p.shape.width,
  p.shape.height,
  p.shape.depth,
  p.seams,
  p.turns,
  p.stops,
  p.patrol,
  for (final a in p.arrows) [a.cells, a.tips, a.relay, a.gem],
].join('|');

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

List<Play> verify(Puzzle p) {
  final cells = <Cell>{};
  final ids = <int>{};
  for (final a in p.arrows) {
    check(ids.add(a.id), 'duplicate id');
    check(a.cells.length >= 2 && a.tips.isNotEmpty, 'short arrow');
    Cell? prev;
    for (final cell in a.cells) {
      check(cells.add(cell), 'overlap on $cell');
      check(p.shape.contains(cell), 'invalid cell $cell');
      if (prev != null) {
        check(
          Dir.values.any(
            (d) =>
                cell.step(d) == prev ||
                (!p.shape.contains(cell.step(d)) &&
                    p.shape.across(cell, d).$1 == prev),
          ),
          'gap between $prev and $cell',
        );
      }
      prev = cell;
    }
    for (final (c, d) in a.tips) {
      check(
        a.cells.contains(c) && !a.cells.contains(c.step(d)),
        'invalid arrow tip',
      );
    }
  }
  check(cells.map((c) => c.side).toSet().length == 6, 'empty face');
  for (final c in [...p.stops, ...p.turns.keys, ...p.patrol]) {
    check(p.shape.contains(c) && cells.add(c), 'obstacle overlap $c');
  }
  var s = p.start();
  final moves = solve(s);
  check(moves != null, 'no solution');
  for (final move in moves!) {
    final turn = s.play(move);
    check(!turn.hit && !move.cut, 'invalid solution');
    s = turn.after;
  }
  check(s.won && s.hearts == p.hearts, 'incomplete solution');
  return moves;
}

List<Play> safePlays(Position state) => [
  for (final arrow in state.pieces.values)
    for (var i = 0; i < arrow.tips.length; i++)
      if (!state.trace(arrow, i).blocked) Play(arrow.id, i),
];

/// Try a different safe order. A player can use any tip, even one the
/// canonical solution never touches. Only wait when every path is blocked.
void shuffledSolution(Puzzle puzzle, int seed) {
  final random = math.Random(seed);
  var state = puzzle.start();
  var waits = 0;
  while (!state.won) {
    final safe = safePlays(state);
    if (safe.isEmpty) {
      check(++waits < puzzle.patrol.length, 'deadlock on shuffle $seed');
      state = state.play(const Play.wait()).after;
      continue;
    }
    waits = 0;
    final turn = state.play(safe[random.nextInt(safe.length)]);
    check(!turn.hit, 'unsafe selection on shuffle $seed');
    state = turn.after;
    check(
      state.moves <= puzzle.arrows.length + puzzle.stops.length,
      'no progress on shuffle $seed',
    );
  }
}

/// Counts a double or fork once per tip. Sample the real board before each
/// launch, including the patrol and parked arrows. Free waits are excluded.
class Challenge {
  Challenge(Puzzle p, List<Play> solution)
    : arrows = p.arrows.length,
      waves = layers(p) {
    for (final f in Face.values) {
      area += p.shape.cols(f) * p.shape.rows(f);
    }
    for (final a in p.arrows) {
      tips += a.tips.length;
      cells += a.cells.length;
      // A fold across an edge is separate from a bend within one face.
      for (var i = 1; i < a.cells.length - 1; i++) {
        final prev = a.cells[i - 1], next = a.cells[i + 1];
        if (prev.side == a.cells[i].side &&
            next.side == prev.side &&
            prev.x != next.x &&
            prev.y != next.y) {
          bends++;
        }
      }
    }

    var state = p.start();
    for (final move in solution) {
      if (!move.waiting) {
        final safe = safePlays(state).length;
        final remaining = state.pieces.values.fold<int>(
          0,
          (n, a) => n + a.tips.length,
        );
        if (moves == 0) opening = safe;
        if (moves < 10) firstTen += safe / remaining;
        meanSafe += safe / remaining;
        moves++;
      }
      final turn = state.play(move);
      chain |= turn.flights.length > 1;
      for (final f in turn.flights) {
        final route = f.trace.route;
        wrap |= route.any((t) => t.$1.side != route.first.$1.side);
        turnTile |= route.any((t) => p.turns.containsKey(t.$1));
        park |= f.trace.outcome == Outcome.park;
        snake |= route.any((t) => p.patrol.contains(t.$1));
      }
      state = turn.after;
    }
    firstTen /= math.min(10, moves);
    meanSafe /= moves;
  }

  final int arrows, waves;
  int area = 0, cells = 0, bends = 0, tips = 0, opening = 0, moves = 0;
  double firstTen = 0, meanSafe = 0;
  bool wrap = false,
      turnTile = false,
      park = false,
      chain = false,
      snake = false;
}

void report(String label, List<Challenge> group) {
  num sum(num Function(Challenge) read) =>
      group.fold<num>(0, (s, v) => s + read(v));
  String mean(num Function(Challenge) read) =>
      (sum(read) / group.length).toStringAsFixed(1);
  String percent(num ratio) => '${(100 * ratio).round()}%';
  final arrows = group.map((v) => v.arrows);
  final total = sum((v) => v.arrows);
  final row = [
    mean((v) => v.arrows),
    percent(sum((v) => v.cells) / sum((v) => v.area)),
    (sum((v) => v.cells) / total).toStringAsFixed(2),
    (sum((v) => v.bends) / total).toStringAsFixed(2),
    mean((v) => v.waves),
    mean((v) => v.opening),
    percent(sum((v) => v.opening) / sum((v) => v.tips)),
    percent(sum((v) => v.firstTen) / group.length),
    percent(sum((v) => v.meanSafe) / group.length),
    mean((v) => v.moves),
    '${arrows.reduce(math.min)}–${arrows.reduce(math.max)}',
  ];
  stdout.writeln(label.padRight(12) + row.map((v) => v.padLeft(8)).join());
}

void main(List<String> args) {
  final extra = args.isEmpty || args.first.startsWith('--')
      ? 0
      : int.parse(args.first);
  final shuffle = args.contains('--shuffle');
  final compare = args.contains('--compare');
  final seen = <String>{};
  final time = Stopwatch()..start();
  var boards = 0;
  final counts = <String, int>{};
  void count(String label, bool ok) {
    if (ok) counts[label] = (counts[label] ?? 0) + 1;
  }

  stdout.writeln(
    'Cells and bends per arrow. Open = safe tips at the start. '
    'First10 and Run = mean share of safe tips before each launch.',
  );
  stdout.writeln(
    'Levels        Arrows    Fill   Cells   Bends  Layers    Open   Open% First10     Run   Moves   Range',
  );
  for (var lo = 1; lo <= campaignLength; lo += 20) {
    final current = <Challenge>[], previous = <Challenge>[];
    final hi = math.min(lo + 19, campaignLength);
    for (var i = lo; i <= hi; i++) {
      final recipe = Recipe(Mode.campaign, i);
      try {
        if (compare) {
          final old = recipe.build(legacy: true);
          previous.add(Challenge(old, verify(old)));
        }
        final p = recipe.build();
        final c = Challenge(p, verify(p));
        current.add(c);
        if (shuffle) {
          for (var j = 0; j < 3; j++) {
            shuffledSolution(p, i * 3 + j);
          }
        }
        check(seen.add(fingerprint(p)), 'duplicate board');
        boards++;
        count('multiple heads', p.arrows.any((a) => a.tips.length > 1));
        count('fork', p.arrows.any((a) => a.tips.length == 3));
        count(
          'folded body',
          p.arrows.any((a) => a.cells.first.side != a.cells.last.side),
        );
        count('relay', p.arrows.any((a) => a.relay));
        count('wrap', c.wrap);
        count('turn', c.turnTile);
        count('park', c.park);
        count('chain', c.chain);
        count('snake', c.snake);
        if (args.contains('--detail')) {
          stdout.writeln(
            '$i -> ${c.arrows} / ${c.waves} layers / '
            '${c.opening}/${c.tips} open / ${c.moves} moves / '
            '${c.bends} bends / first10=${(100 * c.firstTen).round()}% / '
            'wrap=${c.wrap} turn=${c.turnTile} stop=${c.park} '
            'chain=${c.chain} snake=${c.snake}',
          );
        }
        if (i == 1) {
          if (compare) report('Old 1', previous);
          report('1', current);
        }
      } catch (e) {
        throw StateError('Level $i failed: $e');
      }
    }
    if (compare) report('Old $lo–$hi', previous);
    report('$lo–$hi', current);
  }
  stdout.writeln(counts);
  for (final mode in Mode.values.skip(1)) {
    for (var i = 1; i <= extra; i++) {
      final number = mode == Mode.daily ? dayKey(DateTime(2026, 1, i)) : i;
      try {
        final p = Recipe(mode, number).build();
        verify(p);
        if (shuffle) shuffledSolution(p, number + mode.index);
      } catch (e) {
        throw StateError('${mode.name} $number failed: $e');
      }
      boards++;
    }
  }
  stdout.writeln(
    'Verified $boards boards, ${seen.length} unique campaign layouts in ${time.elapsedMilliseconds} ms.',
  );
  if (shuffle) {
    stdout.writeln(
      'Completed ${campaignLength * 3 + extra * 4} shuffled solutions.',
    );
  }
}
