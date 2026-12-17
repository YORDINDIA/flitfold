import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flitfold/board.dart';
import 'package:flitfold/game.dart';
import 'package:flitfold/levels.dart';
import 'package:flitfold/main.dart';
import 'package:flitfold/play.dart';
import 'package:flitfold/save.dart';
import 'package:flitfold/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const capture = bool.fromEnvironment('CAPTURE');
const boundary = ValueKey('screen');

// Record only saves requested by the UI. Disk writes are covered in save_test.
class _SavedScreen extends SaveStore {
  _SavedScreen() : super(Directory.systemTemp);

  String? snapshot;

  @override
  Future<void> save(Profile profile) async {
    snapshot = jsonEncode(profile.toJson());
  }

  Profile reload() => Profile.read(jsonDecode(snapshot!));
}

Future<void> screenshot(
  WidgetTester t,
  String name, {
  bool settle = true,
}) async {
  if (!capture) return;
  if (settle) await t.pumpAndSettle();
  final layer = t.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
  await t.runAsync(() async {
    final image = await layer.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/screens/$name.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> start(
  WidgetTester t,
  Profile p, {
  Size size = const Size(390, 810),
  SaveStore? store,
  bool storageError = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: Flitfold(
        profile: p,
        store: store,
        storageError: storageError,
        key: ObjectKey(p),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Finder button(String name) =>
    find.byWidgetPredicate((w) => w is TileButton && w.name == name);

Future<void> press(WidgetTester t, String name) async {
  final f = button(name);
  expect(f, findsOneWidget, reason: name);
  await t.ensureVisible(f);
  expect(f.hitTestable(), findsOneWidget, reason: name);
  await t.tap(f);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> systemBack(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void expectWelcomeActions(WidgetTester t) {
  // All our fixtures run at 1 physical pixel per logical pixel.
  final safe = t.view.padding, size = t.view.physicalSize;
  for (final name in ['Play level 1', 'Practice', 'Home']) {
    expect(button(name).hitTestable(), findsOneWidget, reason: name);
    final rect = t.getRect(button(name));
    expect(rect.shortestSide, greaterThanOrEqualTo(48), reason: name);
    expect(rect.top, greaterThanOrEqualTo(safe.top), reason: name);
    expect(
      rect.bottom,
      lessThanOrEqualTo(size.height - safe.bottom),
      reason: name,
    );
    expect(rect.left, greaterThanOrEqualTo(safe.left), reason: name);
    expect(
      rect.right,
      lessThanOrEqualTo(size.width - safe.right),
      reason: name,
    );
  }
}

Future<void> background(WidgetTester t) async {
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await t.pumpAndSettle();
}

BoardViewState board(WidgetTester t) => t.state(find.byType(BoardView));

PlayRoom room(WidgetTester t) => t.widget(find.byType(PlayRoom));

Offset point(WidgetTester t, Play action) {
  final b = board(t);
  final tip = b.widget.position.pieces[action.id]!.tips[action.tip];
  return t.getTopLeft(find.byType(BoardView)) + b.projection.at(tip.$1);
}

// Prefer a long visible route for preview captures. Campaign IDs vary by seed.
Play visibleHead(WidgetTester t, {required bool blocked}) {
  final b = board(t), state = b.widget.position, view = b.projection;
  Play? best;
  var length = 0;
  for (final a in state.pieces.values) {
    for (final (i, (cell, _)) in a.tips.indexed) {
      if (!view.visible(cell.side)) continue;
      final path = state.trace(a, i);
      if (path.blocked != blocked || path.route.length <= length) continue;
      best = Play(a.id, i);
      length = path.route.length;
    }
  }
  expect(best, isNotNull, reason: 'Expected a visible head, blocked=$blocked');
  return best!;
}

void expectLevelOne(WidgetTester t, Profile p) {
  final run = p.last!;
  expect(room(t).practice, isFalse);
  expect(room(t).run, same(run));
  expect((run.mode, run.recipe.number, run.tutorial), (Mode.campaign, 1, -1));
  expect(run.position.moves, 0);
  expect(run.position.hearts, 3);
  expect(run.position.pieces.length, greaterThanOrEqualTo(40));
  expect(
    run.position.occupied,
    const Recipe(Mode.campaign, 1).build().start().occupied,
  );
  expect(board(t).widget.highlight, isNull);
  expect(find.text('New on this board'), findsNothing);
  expect(find.text('Skip'), findsNothing);
  expect(t.widget<TileButton>(button('Hint')).onTap, isNotNull);
}

Future<void> finishPractice(WidgetTester t) async {
  final run = room(t).run;
  expect(room(t).practice, isTrue);
  expect(find.text('Practice'), findsOneWidget);
  expect(run.position.pieces.length, 9);
  expect(run.tutorial, 0);
  await t.tapAt(point(t, const Play(1)));
  await t.pumpAndSettle();
  expect(run.position.moves, 0);
  expect(run.position.hearts, 3);
  await t.tapAt(point(t, const Play(0)));
  await t.pumpAndSettle();
  expect(run.tutorial, 1);
  final second = point(t, const Play(1));
  final cancelled = await t.startGesture(second);
  await t.pump(const Duration(milliseconds: 400));
  await cancelled.moveBy(const Offset(24, 0));
  await cancelled.up();
  await t.pumpAndSettle();
  expect(find.byType(RouteStrip), findsNothing);
  await t.tapAt(second);
  await t.pumpAndSettle();
  expect(
    run.tutorial,
    1,
    reason: 'A cancelled hold must not enable a quick tap.',
  );
  expect(run.position.moves, 1);
  final hold = await t.startGesture(second);
  await t.pump(const Duration(milliseconds: 450));
  expect(find.byType(RouteStrip), findsOneWidget);
  await hold.up();
  await t.pumpAndSettle();
  expect(run.tutorial, 2);
  expect(run.position.pieces.length, 7);
  await t.drag(find.byType(BoardView), const Offset(124, 40));
  await t.pumpAndSettle();
}

Future<void> solveOnScreen(WidgetTester t, Run run) async {
  var capturedChain = false;
  for (final action in solve(run.position)!) {
    final before = run.position;
    if (action.waiting) {
      await press(t, 'Wait');
      expect(run.position.moves, before.moves);
      continue;
    }
    await press(t, 'Hint');
    await t.tapAt(point(t, action));
    await t.pump();
    if (!capturedChain &&
        before.pieces.length > run.position.pieces.length + 1) {
      capturedChain = true;
      await t.pump(const Duration(milliseconds: 225));
      await screenshot(t, 'chain', settle: false);
    }
    await t.pumpAndSettle();
    expect(run.position.moves, before.moves + 1, reason: 'head ${action.id}');
    expect(run.position.hearts, run.puzzle.hearts);
  }
  expect(run.position.won, isTrue);
  if (run.recipe.number == campaignLength) expect(capturedChain, isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (font, path) in [
      ('Nunito', 'assets/fonts/Nunito.ttf'),
      ('Lilita', 'assets/fonts/LilitaOne.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      final loader = FontLoader(font)..addFont(rootBundle.load(path));
      await loader.load();
    }
  });

  testWidgets(
    'First visit starts a hard Level 1, then saves, resumes and wins by touch',
    (t) async {
      final store = _SavedScreen(), fresh = Profile();
      await start(t, fresh, store: store);
      expect(find.text('How to play'), findsWidgets);
      await screenshot(t, 'welcome');
      expectWelcomeActions(t);
      expect(fresh.last, isNull);
      await press(t, 'Play level 1');
      expect(fresh.welcomed, isTrue);
      expectLevelOne(t, fresh);
      expect(find.text('Hard'), findsOneWidget);
      await screenshot(t, 'level-1');
      final run = fresh.last!, initial = run.position;
      final clear = visibleHead(t, blocked: false);
      final head = point(t, clear);
      final hold = await t.startGesture(head);
      await t.pump(const Duration(milliseconds: 450));
      expect(find.byType(RouteStrip), findsOneWidget);
      expect(find.textContaining('Lift to launch'), findsOneWidget);
      expect(point(t, clear), head);
      expect(run.position, same(initial));
      await screenshot(t, 'preview');
      await hold.up();
      await t.pump();
      await t.pump(const Duration(milliseconds: 196));
      await screenshot(t, 'launch', settle: false);
      await t.pumpAndSettle();
      expect(run.position.pieces.containsKey(clear.id), isFalse);
      expect(run.position.moves, 1);
      await press(t, 'Undo');
      expect(run.position, same(initial));
      await t.tapAt(point(t, clear));
      await t.pumpAndSettle();
      expect(run.position.moves, 1);
      await background(t);
      expect(find.text('Paused'), findsOneWidget);
      await screenshot(t, 'pause');
      await press(t, 'Home');
      final loaded = store.reload();
      await start(t, loaded, store: store);
      expect(button('Play level 1'), findsNothing);
      await press(t, 'Resume');
      final resumed = loaded.last!;
      expect(resumed.position.occupied, run.position.occupied);
      expect(resumed.position.moves, 1);
      await press(t, 'Reset view');
      await screenshot(t, 'play');
      await press(t, 'Undo');
      expect(resumed.position.moves, 0);
      await solveOnScreen(t, resumed);
      await screenshot(t, 'win');
      expect(loaded.unlocked, 2);
      expect(loaded.stars.first, 2);
      expect(find.text('Board clear!'), findsOneWidget);
      await press(t, 'Next level');
      expect(loaded.last!.recipe.number, 2);
      await press(t, 'Restart');
      await press(t, 'Restart board');
      expect(loaded.last!.position.moves, 0);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Storage warning leaves the welcome and game controls usable', (
    t,
  ) async {
    final p = Profile();
    await start(t, p, size: const Size(320, 530), storageError: true);
    final warning = find.textContaining('Storage unavailable');
    expect(warning, findsOneWidget);
    await screenshot(t, 'welcome-storage-error');
    expectWelcomeActions(t);
    expect(
      t.getRect(button('Play level 1')).bottom,
      lessThan(t.getRect(warning).top),
    );
    await press(t, 'Play level 1');
    expectLevelOne(t, p);
    await press(t, 'Hint');
    expect(p.last!.assists, 1);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Optional practice requires a real hold, then opens Level 1', (
    t,
  ) async {
    final p = Profile(), store = _SavedScreen();
    await start(t, p, store: store);
    await press(t, 'Practice');
    expect(p.last, isNull);
    await screenshot(t, 'tutorial');
    await finishPractice(t);
    expectLevelOne(t, p);
    expect(p.welcomed, isTrue);
    expect(p.completed, 0);
    expect((p.coins, p.cuts), (40, 2));
    expect(store.reload().last!.position.moves, 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Home, system back, practice exit and skip on the first visit', (
    t,
  ) async {
    for (final exit in ['Home', 'System back', 'Exit tutorial', 'Skip']) {
      final p = Profile(), store = _SavedScreen();
      await start(t, p, store: store);
      await background(t);
      expect(button('Play level 1'), findsOneWidget);
      expect(store.reload().welcomed, isFalse);
      switch (exit) {
        case 'Home':
          await press(t, 'Home');
          await screenshot(t, 'home');
        case 'System back':
          await systemBack(t);
        case 'Exit tutorial':
          await press(t, 'Practice');
          await t.tapAt(point(t, const Play(0)));
          await t.pumpAndSettle();
          await systemBack(t);
          expect(find.text('Paused'), findsOneWidget);
          await press(t, 'Exit tutorial');
        case 'Skip':
          await press(t, 'Practice');
          await t.tap(find.text('Skip'));
          await t.pumpAndSettle();
          expectLevelOne(t, p);
      }
      if (exit != 'Skip') {
        expect(button('Play'), findsOneWidget);
        expect(p.runs, isEmpty);
      }
      final loaded = store.reload();
      expect(loaded.welcomed, isTrue, reason: exit);
      await start(t, loaded);
      expect(button('Play level 1'), findsNothing);
      expect(button(exit == 'Skip' ? 'Resume' : 'Play'), findsOneWidget);
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'A returning player can resume a classic board, then restart hard',
    (t) async {
      final data = Profile().toJson()
        ..remove('welcomed')
        ..['runs'] = [
          {
            'mode': 'campaign',
            'number': 1,
            'elapsed': 0,
            'assists': 0,
            'revive': -1,
            'tutorial': 1,
            'history': [
              [0, 0, false],
            ],
          },
        ];
      final p = Profile.read(data);
      await start(t, p);
      expect(button('Play level 1'), findsNothing);
      await press(t, 'Resume');
      expect(p.last!.legacy, isTrue);
      expect(p.last!.position.pieces.length, 8);
      expect(find.text('Classic'), findsOneWidget);
      await t.tap(find.text('Skip'));
      await t.pumpAndSettle();
      expect(p.last!.tutorial, -1);
      expect(p.last!.position.moves, 1);
      await press(t, 'Restart');
      await press(t, 'Restart board');
      expectLevelOne(t, p);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reopening the guide and practicing preserves saved boards and purchases',
    (t) async {
      final p = Profile()..welcomed = true;
      final store = _SavedScreen();
      p.enter(const Recipe(Mode.timed, 1)).elapsedMs = 7200;
      final campaign = p.enter(const Recipe(Mode.campaign, 1));
      p.play(campaign, hint(campaign.position)!);
      campaign.view = [.2, .5, 1.7, .02, .01];
      await start(t, p, store: store);
      await press(t, 'Shop');
      await press(t, 'Unlock Honey for 35 coins');
      await press(t, 'Back');
      final saved = jsonEncode(p.runs.values.map((r) => r.toJson()).toList());
      await press(t, 'Settings');
      await press(t, 'How to play');
      expect(button('Play level 1'), findsNothing);
      await screenshot(t, 'guide');
      await press(t, 'Back');
      await press(t, 'How to play');
      await systemBack(t);
      await press(t, 'How to play');
      await press(t, 'Practice');
      await finishPractice(t);
      expect(button('How to play'), findsOneWidget);
      await press(t, 'Play the tutorial');
      await press(t, 'Pause');
      await press(t, 'Exit tutorial');
      await press(t, 'Play the tutorial');
      await t.tap(find.text('Skip'));
      await t.pumpAndSettle();
      expect(button('How to play'), findsOneWidget);
      await press(t, 'Back');
      await press(t, 'Resume');
      expect(room(t).run, same(campaign));
      expect(board(t).orbit.zoom, 1.7);
      final loaded = store.reload();
      expect(
        jsonEncode(loaded.runs.values.map((r) => r.toJson()).toList()),
        saved,
      );
      expect((loaded.coins, loaded.cuts, loaded.options.skin), (5, 2, 1));
      expect(loaded.skins, contains(1));
      expect(loaded.completed, 0);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('A failed board can be retried or resumed with coins', (t) async {
    final p = Profile()..welcomed = true;
    await start(t, p);
    await press(t, 'Play');
    final blocked = visibleHead(t, blocked: true);
    for (var i = 0; i < 3; i++) {
      await t.tapAt(point(t, blocked));
      if (i == 0) {
        await t.pump();
        await t.pump(const Duration(milliseconds: 202));
        await screenshot(t, 'bounce', settle: false);
      }
      await t.pumpAndSettle();
      if (i == 0) await screenshot(t, 'last-hit');
    }
    expect(p.last!.failed, isTrue);
    await screenshot(t, 'fail');
    await press(t, 'Continue for 25 coins');
    expect(p.last!.position.hearts, 3);
    for (var i = 0; i < 3; i++) {
      await t.tapAt(point(t, blocked));
      await t.pumpAndSettle();
    }
    await press(t, 'Try again');
    expect(p.last!.position.moves, 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'One-heart challenge introduces the rule and ends on one blocked move',
    (t) async {
      final p = Profile()
        ..welcomed = true
        ..seen.addAll(List.generate(8, (i) => i));
      p.stars.fillRange(0, 99, 3);
      await start(t, p);
      await press(t, 'Play');
      expect(find.text('One heart'), findsOneWidget);
      await press(t, 'Play');
      final run = p.last!;
      final blocked = run.position.pieces.values.firstWhere(
        (a) => run.position.trace(a).blocked,
      );
      final target = Play(blocked.id);
      board(t).focus(target);
      await t.pumpAndSettle();
      await t.tapAt(point(t, target));
      await t.pumpAndSettle();
      expect(find.text('Out of hearts'), findsOneWidget);
      await press(t, 'Try again');
      expect(p.last!.position.hearts, 1);
      expect(p.last!.position.lastHit, isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Small phone, landscape, tablet and menu flows', (t) async {
    final p = Profile();
    await start(t, p, size: const Size(320, 530));
    await screenshot(t, 'welcome-compact');
    expectWelcomeActions(t);
    await press(t, 'Home');
    await screenshot(t, 'compact');
    for (final name in ['Levels', 'Modes', 'Rewards', 'Shop', 'Settings']) {
      await press(t, name);
      await screenshot(t, name);
      if (name == 'Levels') {
        await press(t, 'Next chapter');
        expect(find.text('Chapter 2'), findsOneWidget);
      }
      if (name == 'Settings') {
        await t.tap(find.text('Dark theme'));
        await t.pumpAndSettle();
        expect(p.options.night, isTrue);
      }
      await press(t, 'Back');
    }
    for (final size in [
      const Size(667, 315),
      const Size(1024, 768),
      const Size(834, 1112),
    ]) {
      final guest = Profile()..options.night = true;
      await start(t, guest, size: size);
      await screenshot(t, 'welcome-${size.width}');
      expectWelcomeActions(t);
      await press(t, 'Play level 1');
      expectLevelOne(t, guest);
      await start(t, p, size: size);
      await screenshot(t, 'home-${size.width}');
      await press(t, p.last == null ? 'Play' : 'Resume');
      await screenshot(t, 'play-${size.width}');
      await press(t, 'Pause');
      await press(t, 'Settings');
      await press(t, 'Back');
      await press(t, 'Home');
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Notches and large text keep menus and play controls usable', (
    t,
  ) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    t.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(t.view.resetPadding);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final p = Profile();
    await start(t, p, size: const Size(320, 568));
    await screenshot(t, 'welcome-notch');
    expectWelcomeActions(t);
    final playRect = t.getRect(button('Play level 1'));
    await t.drag(find.byType(Scrollbar), const Offset(0, -350));
    await t.pumpAndSettle();
    expect(find.textContaining('Reset view').hitTestable(), findsOneWidget);
    expect(t.getRect(button('Play level 1')), playRect);
    expectWelcomeActions(t);
    await screenshot(t, 'welcome-notch-rules');
    await press(t, 'Home');
    for (final name in ['Modes', 'Levels', 'Shop', 'Rewards', 'Settings']) {
      await press(t, name);
      if (name == 'Modes') await screenshot(t, 'large-text');
      await press(t, 'Back');
    }
    await press(t, 'Play');
    await screenshot(t, 'notch');
    final blocked = visibleHead(t, blocked: true);
    final head = point(t, blocked);
    final hold = await t.startGesture(head);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(RouteStrip), findsOneWidget);
    await screenshot(t, 'notch-hold');
    expect(point(t, blocked), head);
    await hold.cancel();
    await t.pumpAndSettle();
    t.view.padding = const FakeViewPadding(left: 44, right: 44, bottom: 21);
    t.view.physicalSize = const Size(568, 320);
    await t.pumpAndSettle();
    await screenshot(t, 'notch-wide');
    await press(t, 'Pause');
    await press(t, 'Home');
    await press(t, 'Settings');
    await press(t, 'How to play');
    await screenshot(t, 'guide-notch-wide');
    await press(t, 'Back');
    final guest = Profile();
    await start(t, guest, size: const Size(568, 320));
    await screenshot(t, 'welcome-notch-wide');
    expectWelcomeActions(t);
    await press(t, 'Practice');
    await screenshot(t, 'practice-notch-wide');
    await t.tapAt(point(t, const Play(0)));
    await t.pumpAndSettle();
    expect(room(t).run.tutorial, 1);
    await press(t, 'Restart');
    await press(t, 'Restart board');
    expect(room(t).run.tutorial, 0);
    expect(guest.runs, isEmpty);
    final skip = find.byType(TextButton);
    expect(skip.hitTestable(), findsOneWidget);
    await t.tap(skip);
    await t.pumpAndSettle();
    expectLevelOne(t, guest);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Shop, reward, cutter, undo and level replacement respect progress',
    (t) async {
      final p = Profile()..welcomed = true;
      p.stars[0] = 3;
      p.coins = 150;
      p.earned[Track.collection.index] = 10;
      await start(t, p);
      await press(t, 'Shop');
      await press(t, 'Unlock Honey for 35 coins');
      await press(t, 'Unlock Sunset for 45 coins');
      await press(t, 'Buy 2 for 30 coins');
      expect(p.coins, 40);
      expect(p.cuts, 4);
      expect((p.options.skin, p.options.scene), (1, 1));
      await press(t, 'Back');
      await screenshot(t, 'sunset');
      await press(t, 'Rewards');
      await press(t, 'Claim 25 coins');
      expect(p.coins, 65);
      await press(t, 'Back');
      await press(t, 'Levels');
      await press(t, 'Level 1');
      await press(t, 'Cut');
      await t.tapAt(point(t, visibleHead(t, blocked: true)));
      await t.pumpAndSettle();
      expect(p.cuts, 3);
      expect(p.last!.position.hearts, 3);
      await press(t, 'Undo');
      expect(p.cuts, 4);
      await t.tapAt(point(t, visibleHead(t, blocked: false)));
      await t.pumpAndSettle();
      await press(t, 'Pause');
      await press(t, 'Home');
      await press(t, 'Levels');
      await press(t, 'Level 2');
      expect(find.text('Replace saved board?'), findsOneWidget);
      await press(t, 'Keep playing');
      expect(p.last!.position.moves, 1);
      await press(t, 'Pause');
      await press(t, 'Home');
      await press(t, 'Levels');
      await press(t, 'Level 2');
      await press(t, 'Start new board');
      expect(p.last!.recipe.number, 2);
      expect(p.last!.position.moves, 0);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Timed play stops under a rules sheet, expires and extends once',
    (t) async {
      final p = Profile()..welcomed = true;
      final r = p.enter(const Recipe(Mode.timed, 1));
      r.elapsedMs = r.timeLimit - 1000;
      await start(t, p);
      await press(t, 'Resume');
      expect(find.text('New on this board'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      expect(r.secondsLeft, 1);
      await press(t, 'Play');
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(find.text('Time is up'), findsOneWidget);
      await press(t, 'Continue for 25 coins');
      expect(r.secondsLeft, 45);
      expect(p.coins, 15);
      await t.pump(const Duration(seconds: 45));
      await t.pumpAndSettle();
      expect(find.text('Time is up'), findsOneWidget);
      expect(button('Continue for 25 coins'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Modes start independent runs and pausing stops the clock', (
    t,
  ) async {
    final p = Profile()
      ..welcomed = true
      ..seen.addAll(List.generate(9, (i) => i));
    await start(t, p);
    for (final mode in [Mode.timed, Mode.limited, Mode.daily, Mode.endless]) {
      await press(t, 'Modes');
      await press(t, modeName(mode));
      expect(p.last!.mode, mode);
      if (mode == Mode.timed) {
        await t.pump(const Duration(seconds: 2));
        expect(p.last!.elapsedMs, greaterThanOrEqualTo(2000));
      }
      await press(t, 'Pause');
      final elapsed = p.last!.elapsedMs;
      await t.pump(const Duration(seconds: 3));
      expect(p.last!.elapsedMs, elapsed);
      await press(t, 'Home');
    }
    expect(p.runs.length, 4);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Advanced board, all finishes, pinch and cancel preview', (
    t,
  ) async {
    final p = Profile()
      ..welcomed = true
      ..seen.addAll(List.generate(9, (i) => i));
    p.stars.fillRange(0, 199, 3);
    await start(t, p);
    await press(t, 'Play');
    for (var skin = 0; skin < 5; skin++) {
      p.options.skin = skin;
      p.options.night = skin.isOdd;
      await press(t, 'Pause');
      await press(t, 'Settings');
      await t.tap(find.text('Grid lines'));
      await t.pumpAndSettle();
      await press(t, 'Back');
      await press(t, 'Resume');
      await screenshot(t, 'finish-$skin');
    }
    final original = p.last!.position;
    final center = t.getCenter(find.byType(BoardView));
    final a = await t.startGesture(center - const Offset(45, 0), pointer: 1);
    final b = await t.startGesture(center + const Offset(45, 0), pointer: 2);
    await b.moveBy(const Offset(90, 0));
    await b.up();
    await a.up();
    await t.pumpAndSettle();
    expect(board(t).orbit.zoom, greaterThan(1.5));
    expect(p.last!.position, original);
    await press(t, 'Reset view');
    expect(board(t).orbit.zoom, 1);
    final folded = original.pieces.values.firstWhere(
      (p) => p.cells.first.side != p.cells.last.side,
    );
    final target = Play(folded.id);
    board(t).focus(target);
    await t.pumpAndSettle();
    final head = point(t, target);
    final hold = await t.startGesture(head, pointer: 3);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(RouteStrip), findsOneWidget);
    for (final face in {folded.cells.first.side, folded.cells.last.side}) {
      expect(find.text(face.name), findsOneWidget);
    }
    final offset = Offset(head.dx < center.dx ? 44 : -44, 0);
    final second = await t.startGesture(head + offset, pointer: 4);
    await second.moveBy(offset * 2);
    await t.pumpAndSettle();
    expect(board(t).orbit.zoom, greaterThan(2.9));
    expect(find.byType(RouteStrip), findsOneWidget);
    await screenshot(t, 'zoom');
    await hold.up();
    await second.up();
    await t.pumpAndSettle();
    expect(p.last!.position, original);
    expect(find.byType(RouteStrip), findsNothing);
    await press(t, 'Reset view');
    t.view.physicalSize = const Size(650, 295);
    await t.pumpAndSettle();
    await screenshot(t, 'expert-wide');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'A second touch outside the board and a cancelled hold are safe',
    (t) async {
      final p = Profile()..welcomed = true;
      await start(t, p);
      await press(t, 'Play');
      final original = p.last!.position;
      final head = point(t, visibleHead(t, blocked: true));
      for (final reverse in [false, true]) {
        final a = await t.startGesture(
          reverse ? const Offset(192, 23) : head,
          pointer: 1,
        );
        final b = await t.startGesture(
          reverse ? head : const Offset(192, 23),
          pointer: 2,
        );
        await b.up();
        await a.up();
        await t.pumpAndSettle();
        expect(p.last!.position, original);
      }
      final hold = await t.startGesture(head);
      await t.pump(const Duration(milliseconds: 380));
      expect(find.textContaining('Blocked on'), findsOneWidget);
      await screenshot(t, 'blocked');
      await hold.moveBy(const Offset(26, 0));
      await hold.moveTo(head);
      await hold.up();
      await t.pumpAndSettle();
      expect(p.last!.position, original);
      final cancel = await t.startGesture(head);
      await t.pump(const Duration(milliseconds: 400));
      await cancel.cancel();
      await t.pumpAndSettle();
      expect(p.last!.position, original);
      expect(find.byType(RouteStrip), findsNothing);
      final interrupted = await t.startGesture(head);
      await t.pump(const Duration(milliseconds: 400));
      await background(t);
      await interrupted.up();
      await t.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
      await systemBack(t);
      expect(p.last!.position, original);
      expect(find.byType(RouteStrip), findsNothing);
      await t.dragFrom(head, const Offset(55, 22));
      await t.pumpAndSettle();
      expect(p.last!.position, original);
      expect(board(t).orbit.yaw, isNot(const Orbit().yaw));
      await press(t, 'Reset view');
      final intent = await t.startGesture(head);
      await t.pump(const Duration(milliseconds: 400));
      expect(p.last!.position, original);
      await intent.up();
      await t.pumpAndSettle();
      expect(p.last!.position.moves, 1);
      expect(p.last!.position.hearts, original.hearts - 1);
      expect(p.last!.position.pieces.length, original.pieces.length);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Level 200 can be cleared through the rendered heads and free waits',
    (t) async {
      final p = Profile()
        ..welcomed = true
        ..seen.addAll(List.generate(9, (i) => i));
      p.stars.fillRange(0, 199, 3);
      await start(t, p);
      await press(t, 'Play');
      final run = p.last!;
      await solveOnScreen(t, run);
      expect(p.completed, 200);
      expect(p.last, isNull);
      expect(button('Next level'), findsNothing);
      await screenshot(t, 'final');
      await press(t, 'Home');
      await t.pumpWidget(const SizedBox());
    },
  );
}
