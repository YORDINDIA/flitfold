import 'dart:ui' as ui;

import 'package:flitfold/board.dart';
import 'package:flitfold/game.dart';
import 'package:flitfold/levels.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/verify.dart' as check;

void main() {
  test('All 200 campaign boards are unique, reachable and solvable', () {
    final layouts = <String>{};
    final alwaysSafe = <int>{};
    for (var n = 1; n <= campaignLength; n++) {
      final p = Recipe(Mode.campaign, n).build();
      check.verify(p);
      // Changing IDs, colors or gem placement alone cannot create a new board.
      final paths = [for (final a in p.arrows) a.cells.join('|')]..sort();
      expect(layouts.add(paths.join('/')), isTrue, reason: 'board $n');
      final s = p.start();
      // Colors depend on IDs. A fixed starting ID would reveal a free exit.
      if (n == 1) alwaysSafe.addAll(s.pieces.keys);
      alwaysSafe.retainAll(check.safePlays(s).map((move) => move.id));
      const viewport = Size(320, 280);
      final start = Projection(p.shape, viewport, const Orbit());
      var visibleExits = 0;
      for (final f in Face.values) {
        final view = Projection(p.shape, viewport, const Orbit().face(f));
        for (final a in p.arrows) {
          for (final (index, tip) in a.tips.indexed) {
            if (tip.$1.side != f) continue;
            final hit = view.pick(s, view.at(tip.$1));
            expect(
              (hit?.id, hit?.tip),
              (a.id, index),
              reason: 'board $n, $f, arrow ${a.id}',
            );
            if (start.visible(f)) {
              final initial = start.pick(s, start.at(tip.$1));
              expect(
                (initial?.id, initial?.tip),
                (a.id, index),
                reason: 'board $n, starting view, $f, arrow ${a.id}',
              );
              if (!s.trace(a, index).blocked) visibleExits++;
            }
          }
        }
      }
      expect(visibleExits, isPositive, reason: 'board $n');
    }
    expect(alwaysSafe, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('Level 1 stays constrained through the first ten launches', () {
    final p = const Recipe(Mode.campaign, 1).build();
    expect(p.arrows.length, greaterThanOrEqualTo(40));
    expect(p.hearts, 3);
    expect(check.layers(p), greaterThanOrEqualTo(7));
    // Level 1 has no moving or parked pieces. Every removal order reaching
    // the same remaining IDs has exactly the same exits.
    expect(p.patrol, isEmpty);
    expect(p.stops, isEmpty);
    expect(p.arrows.every((a) => a.tips.length == 1 && !a.relay), isTrue);
    final seen = <String>{};
    void explore(Position state) {
      if (!seen.add(state.pieces.keys.join(','))) return;
      final legal = check.safePlays(state);
      expect(
        legal.length,
        inInclusiveRange(1, state.pieces.length ~/ 4),
        reason: 'turn ${state.moves + 1}, remaining ${state.pieces.keys}',
      );
      if (state.moves == 9) return;
      for (final move in legal) {
        explore(state.play(move).after);
      }
    }

    explore(p.start());
  });

  test('Opening chapter stays dense and the final chapter adds depth', () {
    final early = <check.Challenge>[], late = <check.Challenge>[];
    for (var n = 1; n <= 20; n++) {
      final p = Recipe(Mode.campaign, n).build();
      final c = check.Challenge(p, check.verify(p));
      final label = 'board $n';
      expect(c.arrows, greaterThanOrEqualTo(36), reason: label);
      expect(c.cells / c.area, greaterThanOrEqualTo(.75), reason: label);
      expect(c.bends / c.arrows, greaterThanOrEqualTo(1.5), reason: label);
      expect(c.firstTen, lessThanOrEqualTo(.25), reason: label);
      expect(c.moves, greaterThanOrEqualTo(30), reason: label);
      check.shuffledSolution(p, n);
      early.add(c);
      final last = Recipe(Mode.campaign, campaignLength - 20 + n).build();
      late.add(check.Challenge(last, check.verify(last)));
    }
    // Allow individual boards to vary as each new mechanic arrives.
    for (final measure in <num Function(check.Challenge)>[
      (c) => c.arrows,
      (c) => c.moves,
      (c) => c.waves,
    ]) {
      num sum(List<check.Challenge> group) =>
          group.fold<num>(0, (t, c) => t + measure(c));
      expect(sum(late), greaterThan(sum(early) * 1.5));
    }
  });

  test('Old saves still reconstruct the original boards and arrow IDs', () {
    // Rolling checksum from the 1.0.0+1 source archive. Order and IDs matter
    // because each saved action addresses a tip by arrow ID and tip index.
    var digest = 17;
    for (final recipe in [
      for (var n = 1; n <= campaignLength; n++) Recipe(Mode.campaign, n),
      for (final mode in Mode.values.skip(1))
        for (final n in [1, 9, 30, 100, 200])
          Recipe(mode, mode == Mode.daily ? dayKey(DateTime(2026, 1, n)) : n),
    ]) {
      final p = recipe.build(legacy: true);
      final ids = p.arrows.map((a) => a.id).join(',');
      for (final unit in '${p.hearts}|$ids|${check.fingerprint(p)}'.codeUnits) {
        digest = (31 * digest + unit) & 0xffffffff;
      }
    }
    expect(digest, 0x47e0012d);
  });

  test('Seeded challenges and every first mechanic are reproducible', () {
    final today = dayKey(DateTime(2026, 12, 17, 23, 45));
    final a = Recipe(Mode.daily, today);
    final b = Recipe(Mode.daily, dayKey(DateTime(2026, 12, 17)));
    expect(check.fingerprint(a.build()), check.fingerprint(b.build()));
    expect(
      check.fingerprint(a.build()),
      isNot(check.fingerprint(Recipe(Mode.daily, today + 1).build())),
    );
    Puzzle stage(int n) {
      final recipe = Recipe(Mode.campaign, n);
      final p = recipe.build();
      expect(check.fingerprint(recipe.build()), check.fingerprint(p));
      return p;
    }

    expect(stage(7).arrows.any((a) => a.tips.length > 1), isTrue);
    expect(stage(13).arrows.any((a) => a.relay), isTrue);
    expect(stage(21).seams, isNotEmpty);
    expect(
      stage(25).arrows.any((a) => a.cells.first.side != a.cells.last.side),
      isTrue,
    );
    expect(stage(31).stops, isNotEmpty);
    expect(stage(41).turns, isNotEmpty);
    expect(stage(51).shape.height, isNot(stage(51).shape.width));
    expect(stage(61).arrows.any((a) => a.tips.length == 3), isTrue);
    expect(stage(81).patrol, isNotEmpty);
    expect(stage(100).hearts, 1);
    expect(stage(200).hearts, 1);
    expect(const Recipe(Mode.endless, 1000).build().hearts, 2);
    for (final mode in Mode.values.skip(1)) {
      for (var i = 0; i < 10; i++) {
        final recipe = Recipe(
          mode,
          mode == Mode.daily ? today + i : 1 + 23 * i,
        );
        final p = recipe.build();
        if (i == 0) {
          expect(check.fingerprint(recipe.build()), check.fingerprint(p));
        }
        check.verify(p);
      }
    }
  });

  test('Solver detects a deadlock without guessing or spending hearts', () {
    const f = Face.front;
    final s = Puzzle(const Shape.cube(4), [
      Arrow.line(0, [(f, 0, 0), (f, 1, 0)], Dir.right),
      Arrow.line(1, [(f, 3, 0), (f, 2, 0)], Dir.left),
    ]).start();
    expect(solve(s), isNull);
    expect(s.hearts, 3);
  });

  test('A single launch can unlock a chain in the same turn', () {
    const f = Face.front;
    final s = Puzzle(const Shape.cube(6), [
      Arrow.line(0, [(f, 4, 1), (f, 5, 1)], Dir.right),
      Arrow.line(1, [(f, 2, 1), (f, 3, 1)], Dir.right, relay: true),
      Arrow.line(2, [(f, 0, 1), (f, 1, 1)], Dir.right, relay: true),
    ]).start();
    final result = s.play(const Play(0));
    expect(result.flights.map((f) => f.arrow.id), [0, 1, 2]);
    expect(result.after.won, isTrue);
    expect(result.after.moves, 1);
    expect(s.pieces.length, 3);
  });

  test('A turn, a seam, a stop and a second launch share one route', () {
    const f = Face.front, r = Face.right;
    final s = Puzzle(
      const Shape.cube(4),
      [
        Arrow.line(0, [(f, 1, 3), (f, 1, 2)], Dir.up),
        Arrow.line(1, [(r, 2, 3), (r, 2, 2)], Dir.up),
      ],
      turns: {(f, 1, 1): Dir.right},
      seams: {(f, Dir.right)},
      stops: {(r, 2, 1)},
    ).start();
    final turn = s.play(const Play(0));
    expect(turn.flights.single.trace.outcome, Outcome.park);
    expect(turn.after.pieces[0]!.cells.single, (r, 2, 1));
    expect(turn.after.stops, isEmpty);
    expect(turn.after.trace(turn.after.pieces[1]!).blocker, 0);
    expect(turn.after.play(const Play(0)).after.pieces.length, 1);
  });

  test('A patrol steps only on a safe play or a free wait', () {
    const f = Face.front;
    final s = Puzzle(
      const Shape.cube(5),
      [
        Arrow.line(0, [(f, 0, 0), (f, 1, 0)], Dir.right),
      ],
      patrol: [
        (f, 2, 0),
        (f, 2, 1),
        (f, 2, 2),
        (f, 3, 2),
        (f, 3, 1),
        (f, 3, 0),
      ],
    ).start();
    final blocked = s.play(const Play(0)).after;
    expect(blocked.phase, 0);
    expect(blocked.hearts, 2);
    expect(hint(s)!.waiting, isTrue);
    final route = solve(s)!;
    var next = s;
    for (final action in route) {
      next = next.play(action).after;
    }
    expect(next.moves, 1);
    expect(next.won, isTrue);
  });

  testWidgets('Special pieces draw at all angles on a small screen', (
    tester,
  ) async {
    for (final n in [1, 7, 13, 21, 25, 31, 41, 51, 61, 81, 137, 200]) {
      final s = Recipe(Mode.campaign, n).build().start();
      for (final face in Face.values) {
        await tester.pumpWidget(
          Center(
            child: SizedBox.square(
              dimension: 300,
              child: CustomPaint(
                painter: CubePainter(s, const Orbit().face(face)),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
    'Cached faces match fresh drawings after rotation, moves and skin changes',
    (t) async {
      await t.runAsync(() async {
        final cache = FaceCache();
        final start = const Recipe(Mode.campaign, 200).build().start();
        final moved = start.play(hint(start)!).after;
        const turn = Orbit(yaw: 1.23, pitch: -.87, zoom: 1.25);
        const glass = BoardStyle(skin: 3);
        try {
          for (final (s, o, style) in [
            (start, const Orbit(), const BoardStyle()),
            (start, turn, const BoardStyle()),
            (start, turn, glass),
            (start, const Orbit(), glass),
            (moved, const Orbit(), glass),
            (start, const Orbit(), const BoardStyle(night: true)),
          ]) {
            Future<Uint8List> pixels(FaceCache? storage) async {
              final recorder = ui.PictureRecorder();
              CubePainter(
                s,
                o,
                style: style,
                cache: storage,
              ).paint(Canvas(recorder), const Size(224, 256));
              final picture = recorder.endRecording();
              final image = await picture.toImage(224, 256);
              final data = await image.toByteData();
              image.dispose();
              picture.dispose();
              return data!.buffer.asUint8List();
            }

            expect(listEquals(await pixels(null), await pixels(cache)), isTrue);
          }
        } finally {
          cache.dispose();
        }
      });
    },
  );
}
