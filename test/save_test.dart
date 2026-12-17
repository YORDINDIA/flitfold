import 'dart:convert';
import 'dart:io';

import 'package:flitfold/game.dart';
import 'package:flitfold/levels.dart';
import 'package:flitfold/save.dart';
import 'package:flutter_test/flutter_test.dart';

// Exact files written by the archived v1 SaveStore. Keep these independent
// of today's serializer, generator and tutorial.
const oldLesson =
    '{"v":1,"revision":1,"data":{"options":{"night":false,"grid":true,'
    '"accessible":false,"motion":true,"sound":true,"music":true,'
    '"haptics":true,"sensitivity":1.0,"skin":0,"scene":0},"coins":40,'
    '"cuts":2,"streak":0,"best":0,"trophies":0,"stars":[0,0,0,0,0,0,0,0,0,0,'
    '0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,'
    '0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,'
    '0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,'
    '0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,'
    '0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,'
    '0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"records":[0,0,0,0,0],"skins":[0],'
    '"scenes":[0],"daily":0,"month":0,"week":0,"raceBest":0,"raceGoal":5,'
    '"earned":[0,0,0],"claimed":[0,0,0],"taught":false,"seen":[],'
    '"runs":[{"mode":"campaign","number":1,"elapsed":0,"assists":0,'
    '"revive":-1,"view":null,"tutorial":1,"history":[[0,0,false]]}]}}';

const oldFiveModes =
    '{"v":1,"revision":2,"data":{"options":{"night":true,"grid":true,'
    '"accessible":true,"motion":true,"sound":true,"music":false,'
    '"haptics":false,"sensitivity":1.4,"skin":2,"scene":3},"coins":698,'
    '"cuts":10,"streak":0,"best":23,"trophies":682,"stars":[3,3,3,3,3,3,3,3,'
    '3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,'
    '3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,'
    '3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,'
    '3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,'
    '3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,'
    '3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,0],"records":[199,1,12,5,83],'
    '"skins":[0,1,2],"scenes":[0,3],"daily":20261215,"month":202612,'
    '"week":20261214,"raceBest":15,"raceGoal":16,"earned":[847,78,34],'
    '"claimed":[75,12,1],"taught":true,"seen":[0,1,2,3,4,5,6,7,8],'
    '"runs":[{"mode":"campaign","number":200,"elapsed":0,"assists":0,'
    '"revive":-1,"view":null,"tutorial":-1,"history":[[-1,0,false],[0,0,'
    'false]]},{"mode":"daily","number":20261217,"elapsed":0,"assists":0,'
    '"revive":-1,"view":null,"tutorial":-1,"history":[[0,0,false],[1,0,'
    'false],[3,0,false]]},{"mode":"timed","number":2,"elapsed":101650,'
    '"assists":0,"revive":1,"view":[1.004,0.48,1.7,0.2,-0.11],"tutorial":-1,'
    '"history":[[0,0,false],[1,0,false]]},{"mode":"limited","number":13,'
    '"elapsed":0,"assists":0,"revive":-1,"view":null,"tutorial":-1,'
    '"history":[[4,0,false],[4,0,false],[4,0,false]]},{"mode":"endless",'
    '"number":84,"elapsed":0,"assists":1,"revive":-1,"view":null,'
    '"tutorial":-1,"history":[[86,0,true]]}]}}';

void main() {
  Profile copy(Profile p) => Profile.read(jsonDecode(jsonEncode(p.toJson())));

  Future<Directory> tempDir() async {
    final dir = await Directory.systemTemp.createTemp('flitfold_test_');
    addTearDown(() => dir.delete(recursive: true));
    return dir;
  }

  test(
    'The welcome waits for a choice, including after background saves',
    () async {
      final dir = await tempDir();
      final store = SaveStore(dir);
      final fresh = await store.load();
      expect(fresh.welcomed, isFalse);
      fresh.calendar(DateTime(2026, 12, 17));
      await store.save(fresh);
      final reopened = await store.load();
      expect(reopened.welcomed, isFalse);
      reopened.welcomed = true;
      await store.save(reopened);
      expect((await SaveStore(dir).load()).welcomed, isTrue);
      expect(reopened.taught, isFalse);
    },
  );

  test('Older profiles skip the welcome only after a lesson or progress', () {
    final data = jsonDecode(oldLesson)['data'] as Json;
    data['runs'] = [];
    data['month'] = 202612;
    expect(Profile.read(data).welcomed, isFalse);
    data['taught'] = true;
    expect(Profile.read(data).welcomed, isTrue);
    data['taught'] = false;
    data['records'][Mode.daily.index] = 1;
    expect(Profile.read(data).welcomed, isTrue);
    data['records'][Mode.daily.index] = 0;
    data['stars'][0] = 2;
    expect(Profile.read(data).welcomed, isTrue);
  });

  test('Practice cannot change a campaign, spend items or earn a payout', () {
    final p = Profile()..welcomed = true;
    final campaign = p.enter(const Recipe(Mode.campaign, 1));
    expect(campaign.legacy, isFalse);
    expect(campaign.tutorial, -1);
    expect(
      campaign.puzzle.arrows.length,
      greaterThan(firstBoard().arrows.length),
    );
    p.play(campaign, hint(campaign.position)!);
    final before = jsonEncode(p.toJson());
    final lesson = Run.practice();
    expect(lesson.tutorial, 0);
    expect(lesson.position.occupied, firstBoard().start().occupied);
    expect(lesson.toJson, throwsStateError);
    expect(() => p.play(lesson, const Play(0, 0, true)), throwsStateError);
    lesson.play(const Play(0, 0, true));
    p.undo(lesson);
    for (final action in solve(lesson.position)!) {
      p.play(lesson, action);
    }
    expect(lesson.position.won, isTrue);
    p.finishLesson(lesson);
    expect(() => p.win(lesson, DateTime(2026, 12, 17)), throwsStateError);
    final failed = Run.practice();
    while (!failed.failed) {
      p.play(failed, const Play(1));
    }
    expect(p.revive(failed), isFalse);
    expect(p.last, same(campaign));
    expect(jsonEncode(p.toJson()), before);
    expect(copy(p).last!.tutorial, -1);
  });

  test(
    'An unfinished v1 lesson resumes at its saved step and can finish',
    () async {
      final dir = await tempDir();
      await File('${dir.path}/flitfold-1.json').writeAsString(oldLesson);
      final store = SaveStore(dir);
      final p = await store.load();
      const level = Recipe(Mode.campaign, 1);
      final r = p.enter(level);
      expect(p.welcomed, isTrue);
      expect(p.taught, isFalse);
      expect(r.legacy, isTrue);
      expect(r.tutorial, 1);
      expect(r.position.pieces.length, 8);
      expect(r.position.pieces.containsKey(0), isFalse);
      p.play(r, const Play(1));
      r.tutorial++;
      await store.save(p);
      final q = await SaveStore(dir).load();
      final resumed = q.enter(level);
      expect(resumed.legacy, isTrue);
      expect(resumed.tutorial, 2);
      expect(resumed.position.occupied, r.position.occupied);
      q.finishLesson(resumed);
      expect(copy(q).taught, isTrue);
      expect(copy(q).last!.tutorial, -1);
      for (final action in solve(resumed.position)!) {
        q.play(resumed, action);
      }
      expect(q.win(resumed, DateTime(2026, 12, 17)).first, isTrue);
      expect(q.unlocked, 2);
      final replay = q.enter(level);
      expect(replay.legacy, isFalse);
      expect(replay.tutorial, -1);
      expect(replay.puzzle.arrows.length, greaterThan(r.puzzle.arrows.length));
    },
  );

  test(
    'All v1 modes keep their own board until explicitly restarted',
    () async {
      final dir = await tempDir();
      await File('${dir.path}/flitfold-0.json').writeAsString(oldFiveModes);
      final store = SaveStore(dir);
      final p = await store.load();
      final migrated = jsonDecode(oldFiveModes)['data'] as Json;
      migrated['welcomed'] = true;
      for (final run in migrated['runs']) {
        run['layout'] = 1;
      }
      // Every option, collectible, reward, score, camera and log is unchanged.
      expect(p.toJson(), migrated);
      await store.save(p);
      final q = await store.load();
      expect(q.toJson(), migrated);
      final campaign = q.runs[Mode.campaign]!;
      expect(q.enter(campaign.recipe), same(campaign));
      expect(campaign.position.pieces.length, 84);
      expect(campaign.position.occupied.length, 523);
      expect(campaign.position.phase, 2);
      final move = campaign.undo();
      expect(campaign.position.pieces.length, 86);
      expect(campaign.position.phase, 1);
      expect(campaign.play(move).flights.map((f) => f.arrow.id), [0, 2]);

      final daily = q.runs[Mode.daily]!;
      expect(daily.recipe.number, 20261217);
      expect(daily.position.pieces.length, 36);
      expect(daily.position.stops.length, 1);
      final timed = q.runs[Mode.timed]!;
      expect(timed.revived, isTrue);
      expect(timed.remainingMs, 42350);
      expect(timed.position.pieces.length, 19);
      timed.undo();
      expect(timed.canUndo, isFalse);
      final limited = q.runs[Mode.limited]!;
      expect(limited.failed, isTrue);
      expect(limited.position.hearts, 0);
      expect(q.revive(limited), isTrue);
      expect(limited.position.hearts, 3);
      final endless = q.runs[Mode.endless]!;
      expect(endless.position.pieces.length, 86);
      q.undo(endless);
      expect(q.cuts, 11);
      expect(endless.assists, 0);

      final fresh = q.enter(campaign.recipe, restart: true);
      expect(fresh.legacy, isFalse);
      expect(fresh.started, isFalse);
      expect(fresh.tutorial, -1);
      q.play(fresh, hint(fresh.position)!);
      // Both slots now contain v2 envelopes with a mix of old and new boards.
      await store.save(q);
      await store.save(await store.load());
      final mixed = await SaveStore(dir).load();
      expect(mixed.toJson(), q.toJson());
      for (final mode in Mode.values) {
        final run = mixed.runs[mode]!;
        expect(run.legacy, mode != Mode.campaign);
        expect(run.position.occupied, q.runs[mode]!.position.occupied);
        expect(run.position.snake, q.runs[mode]!.position.snake);
        expect(run.revived, q.runs[mode]!.revived);
        expect(mixed.enter(run.recipe, restart: true).legacy, isFalse);
      }
    },
  );

  test('A saved board stays classic even before the first arrow tap', () {
    final data = jsonDecode(oldLesson)['data'] as Json;
    final log = data['runs'][0] as Json;
    log['history'] = [];
    log['tutorial'] = 0;
    final p = copy(Profile.read(data));
    expect(p.welcomed, isTrue);
    const level = Recipe(Mode.campaign, 1);
    final saved = p.enter(level);
    expect(saved.started, isFalse);
    expect(saved.legacy, isTrue);
    expect(saved.tutorial, 0);
    expect(saved.position.occupied, firstBoard().start().occupied);
    final fresh = p.enter(level, restart: true);
    expect(fresh.legacy, isFalse);
    expect(fresh.tutorial, -1);
    expect(fresh.puzzle.arrows.length, greaterThan(saved.puzzle.arrows.length));
    expect(copy(p).last!.legacy, isFalse);
  });

  test('An invalid v2 layout falls back to the last valid v1 log', () async {
    final dir = await tempDir();
    await File('${dir.path}/flitfold-1.json').writeAsString(oldLesson);
    final store = SaveStore(dir);
    final p = await store.load();
    p.coins = 300;
    await store.save(p);
    final file = File('${dir.path}/flitfold-0.json');
    final latest = jsonDecode(await file.readAsString());
    expect(latest['v'], 2);
    expect(latest['revision'], 2);
    final run = latest['data']['runs'][0] as Json;
    expect(() => Run.read(run, originalSave: true), throwsFormatException);
    for (final layout in [99, null]) {
      if (layout == null) {
        run.remove('layout');
      } else {
        run['layout'] = layout;
      }
      await file.writeAsString(jsonEncode(latest));
      final recovered = await SaveStore(dir).load();
      expect(recovered.coins, 40);
      expect(recovered.last!.legacy, isTrue);
      expect(recovered.last!.tutorial, 1);
    }
  });

  test(
    'Every mode keeps a separate board, camera, position, timer and undo',
    () {
      final p = Profile();
      for (final m in Mode.values) {
        final run = p.enter(Recipe(m, m == Mode.daily ? 20261217 : 1));
        p.play(run, hint(run.position)!);
        run.view = [1.25, .22, 1.5, .2, 0];
        run.elapsedMs = 4230;
      }
      final q = copy(p);
      expect(q.toJson(), p.toJson());
      expect(q.runs.length, 5);
      for (final r in q.runs.values) {
        expect(r.legacy, isFalse);
        expect(r.tutorial, -1);
        expect(r.position.moves, 1);
        expect(r.view, [1.25, .22, 1.5, .2, 0]);
        q.undo(r);
        expect(r.position.moves, 0);
        expect(r.position.pieces.length, r.puzzle.arrows.length);
      }
    },
  );

  test('Failure, a single continue and a cutter survive restart', () {
    final p = Profile();
    final run = p.enter(const Recipe(Mode.campaign, 1));
    final blocked = run.position.pieces.values.firstWhere(
      (a) => run.position.trace(a).blocked,
    );
    for (var i = 0; i < run.puzzle.hearts; i++) {
      p.play(run, Play(blocked.id));
    }
    expect(run.failed, isTrue);
    expect(p.revive(run), isTrue);
    expect(p.revive(run), isFalse);
    expect(run.canUndo, isFalse);
    p.play(run, Play(blocked.id, 0, true));
    final q = copy(p);
    expect(q.coins, 15);
    expect(q.cuts, 1);
    expect(q.last!.position.hearts, run.puzzle.hearts);
    expect(q.last!.position.pieces.containsKey(blocked.id), isFalse);
    q.undo(q.last!);
    expect(q.cuts, 2);
    expect(q.last!.canUndo, isFalse);
  });

  test('Win pays once, opens a level, and does not duplicate daily bonus', () {
    final p = Profile();
    final date = DateTime(2026, 12, 17);
    Payout clear(Mode mode, int n) {
      final r = p.enter(Recipe(mode, n));
      for (final action in solve(r.position)!) {
        p.play(r, action);
      }
      final payout = p.win(r, date);
      expect(() => p.win(r, date), throwsStateError);
      return payout;
    }

    expect(() => p.enter(const Recipe(Mode.campaign, 2)), throwsStateError);
    expect(clear(Mode.campaign, 1).stars, 3);
    expect(p.unlocked, 2);
    expect(clear(Mode.daily, dayKey(date)).first, isTrue);
    expect(clear(Mode.daily, dayKey(date)).first, isFalse);
    expect(p.records[Mode.daily.index], 1);
    expect(p.cuts, 3);
    expect(copy(p).stars.first, 3);
    expect(copy(p).runs, isEmpty);
  });

  test('Move and clock limits fail, and allow one real extension', () {
    final p = Profile();
    final r = p.enter(const Recipe(Mode.timed, 1));
    r.elapsedMs = r.timeLimit - 1;
    expect(r.secondsLeft, 1);
    r.elapsedMs++;
    expect(r.failed, isTrue);
    expect(copy(p).last!.failed, isTrue);
    r.elapsedMs += 65000;
    expect(p.revive(r), isTrue);
    expect(copy(p).last!.secondsLeft, 45);
    final limited = p.enter(const Recipe(Mode.limited, 1));
    // A move limit is attainable by following the verified solution.
    for (final a in solve(limited.position)!) {
      p.play(limited, a);
    }
    expect(limited.position.won, isTrue);
    expect(limited.movesLeft, greaterThanOrEqualTo(0));
    final fresh = p.enter(const Recipe(Mode.limited, 1), restart: true);
    final blocked = fresh.position.pieces.values.firstWhere(
      (a) => fresh.position.trace(a).blocked,
    );
    for (var i = 0; i < 2; i++) {
      p.play(fresh, Play(blocked.id));
    }
    for (final a in solve(fresh.position)!) {
      if (fresh.ended) break;
      p.play(fresh, a);
    }
    expect(fresh.movesLeft, 0);
    expect(fresh.failed, isTrue);
    p.coins = 25;
    expect(p.revive(fresh), isTrue);
    expect(copy(p).last!.movesLeft, 3);
  });

  test('A late campaign save can undo a whole chain and restore a patrol', () {
    final p = Profile()..stars.fillRange(0, 199, 3);
    final r = p.enter(const Recipe(Mode.campaign, 200));
    expect(r.puzzle.patrol, isNotEmpty);
    for (var i = 0; i < 130; i++) {
      r.play(const Play.wait());
    }
    expect(
      (r.toJson()['history'] as List).length,
      lessThan(r.puzzle.patrol.length),
    );
    for (final action in solve(r.position)!) {
      final before = r.position;
      final turn = r.play(action);
      if (turn.flights.length <= 1 || r.ended) continue;
      final loaded = copy(p).last!;
      expect(loaded.position.occupied, r.position.occupied);
      expect(loaded.position.snake, r.position.snake);
      loaded.undo();
      expect(loaded.position.occupied, before.occupied);
      expect(loaded.position.snake, before.snake);
      expect(loaded.position.moves, before.moves);
      expect(loaded.position.stops, before.stops);
      return;
    }
    fail('Expected a chain on level 200');
  });

  test(
    'Writes run in order. A broken latest slot leaves the previous save intact',
    () async {
      final dir = await tempDir();
      final store = SaveStore(dir);
      final p = await store.load();
      p.options.night = true;
      final a = store.save(p);
      p.coins = 321;
      final b = store.save(p);
      p.coins = 900;
      await Future.wait([a, b]);
      expect((await SaveStore(dir).load()).coins, 321);
      await File('${dir.path}/flitfold-0.json').writeAsString('{"v":');
      final backup = await SaveStore(dir).load();
      expect(backup.coins, 40);
      expect(backup.options.night, isTrue);
      await File('${dir.path}/flitfold-0.json').writeAsBytes([0xff, 0xfe, 0]);
      final recovery = SaveStore(dir);
      final lastGood = await recovery.load();
      expect(lastGood.options.night, isTrue);
      lastGood.coins = 87;
      await recovery.save(lastGood);
      expect((await SaveStore(dir).load()).coins, 87);
    },
  );

  test('Claiming a reward is persistent and calendar rollover resets only its track', () {
    final p = Profile()..calendar(DateTime(2026, 11, 30));
    p.earned.setAll(0, [10, 5, 5]);
    for (final t in Track.values) {
      expect(p.ready(t), isTrue);
      p.claim(t);
      final paid = p.coins;
      p.claim(t);
      expect(p.coins, paid);
    }
    final q = copy(p)..calendar(DateTime(2026, 12, 1));
    expect(q.earned, [10, 0, 5]);
    q.calendar(DateTime(2026, 12, 7));
    expect(q.earned, [10, 0, 0]);
    expect(q.raceGoal, 6);
  });
}
