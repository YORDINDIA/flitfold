import 'package:flitfold/game.dart';
import 'package:flitfold/board.dart';
import 'package:flitfold/levels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('A collision costs a heart, leaves the original snapshot intact and can end play', () {
    final initial = firstBoard().start();
    var game = initial;
    for (var i = 2; i >= 0; i--) {
      final result = game.play(const Play(1));
      expect(result.hit, isTrue);
      expect(result.flights.single.trace.blocker, 0);
      game = result.after;
      expect(game.lastHit?.id, 1);
      expect(game.hearts, i);
      expect(game.pieces.length, initial.pieces.length);
    }
    expect(initial.hearts, 3);
    final retry = initial.play(const Play(1)).after;
    expect(retry.play(const Play(0)).after.lastHit, isNull);
    expect(game.lost, isTrue);
    expect(() => game.play(const Play(0)), throwsStateError);
  });

  test('The optional practice board is playable to completion', () {
    var game = firstBoard().start();
    for (var i = 0; i < 9; i++) {
      final turn = game.play(Play(i));
      expect(turn.hit, isFalse);
      game = turn.after;
    }
    expect(game.won, isTrue);
    expect(game.hearts, 3);
  });

  test('Every visible opening arrow accepts taps near its head and body', () {
    final state = const Recipe(Mode.campaign, 1).build().start();
    for (final size in [const Size(320, 260), const Size(390, 490)]) {
      final view = Projection(state.puzzle.shape, size, const Orbit());
      for (final arrow in state.pieces.values) {
        for (final cell in arrow.cells) {
          if (!view.visible(cell.side)) continue;
          final point = view.at(cell);
          for (final delta in const [
            Offset.zero,
            Offset(-3, 0),
            Offset(3, 0),
            Offset(0, -3),
            Offset(0, 3),
          ]) {
            expect(
              view.pick(state, point + delta)?.id,
              arrow.id,
              reason: 'At $size on $cell with touch offset $delta',
            );
          }
        }
      }
    }
  });

  test('Every seam can be traversed in both directions on a prism', () {
    const shape = Shape(3, 5, 7);
    for (final f in Face.values) {
      for (var y = 0; y < shape.rows(f); y++) {
        for (var x = 0; x < shape.cols(f); x++) {
          final c = (f, x, y);
          for (final d in Dir.values) {
            if (shape.contains(c.step(d))) continue;
            final (across, next) = shape.across(c, d);
            expect(shape.contains(across), isTrue);
            expect(shape.across(across, next.opposite), (c, d.opposite));
          }
        }
      }
    }
  });

  testWidgets(
    'A drag, pinch and cancelled hold never launch. A release does.',
    (tester) async {
      final key = GlobalKey<BoardViewState>();
      final plays = <Play>[];
      final game = firstBoard().start();
      await tester.pumpWidget(
        MaterialApp(
          home: BoardView(key: key, position: game, onPlay: plays.add),
        ),
      );
      Offset head() =>
          key.currentState!.projection.at(game.pieces[0]!.tips.single.$1);
      await tester.dragFrom(head(), const Offset(45, 2));
      await tester.pump();
      key.currentState!.reset();
      await tester.pump();
      final a = await tester.startGesture(head(), pointer: 1);
      final b = await tester.startGesture(
        head() + const Offset(90, 20),
        pointer: 2,
      );
      await b.moveBy(const Offset(40, 0));
      await b.up();
      await a.up();
      await tester.pump();
      expect(key.currentState!.orbit.zoom, greaterThan(1));
      key.currentState!.reset();
      await tester.pump();
      final hold = await tester.startGesture(head());
      await tester.pump(const Duration(milliseconds: 380));
      await hold.moveBy(const Offset(30, 0));
      await hold.up();
      await tester.pump();
      expect(plays, isEmpty);
      await tester.tapAt(head());
      expect(plays.single.id, 0);
    },
  );

  testWidgets('A hold released just beyond a dense face cancels', (t) async {
    const side = Face.front;
    final state = Puzzle(const Shape.cube(7), [
      Arrow.line(0, [(side, 3, 1), (side, 3, 0)], Dir.up),
    ]).start();
    final key = GlobalKey<BoardViewState>();
    final launches = <Play>[];
    await t.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox.square(
            dimension: 260,
            child: BoardView(
              key: key,
              initial: const Orbit().face(side),
              position: state,
              onPlay: launches.add,
            ),
          ),
        ),
      ),
    );
    final view = key.currentState!.projection;
    final local = view.at((side, 3, 0));
    final point = t.getTopLeft(find.byType(BoardView)) + local;
    const shift = Offset(0, -13);
    expect(view.pick(state, local + shift), isNull);
    final first = await t.startGesture(point);
    await t.pump(const Duration(milliseconds: 380));
    await first.moveBy(shift);
    await first.up();
    expect(launches, isEmpty);
    final second = await t.startGesture(point);
    await t.pump(const Duration(milliseconds: 380));
    await second.moveBy(const Offset(2, 2));
    await second.up();
    expect(launches.single.id, 0);
  });
}
