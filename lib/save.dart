import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'game.dart';
import 'levels.dart';

typedef Json = Map<String, dynamic>;

class Options {
  bool night = false, grid = true, accessible = false, motion = true;
  bool sound = true, music = true, haptics = true;
  double sensitivity = 1;
  int skin = 0, scene = 0;

  Json toJson() => {
    'night': night,
    'grid': grid,
    'accessible': accessible,
    'motion': motion,
    'sound': sound,
    'music': music,
    'haptics': haptics,
    'sensitivity': sensitivity,
    'skin': skin,
    'scene': scene,
  };

  Options();
  Options.read(Json json) {
    night = json['night'];
    grid = json['grid'];
    accessible = json['accessible'];
    motion = json['motion'];
    sound = json['sound'];
    music = json['music'];
    haptics = json['haptics'];
    sensitivity = (json['sensitivity'] as num).toDouble().clamp(.5, 1.8);
    skin = (json['skin'] as int).clamp(0, 4);
    scene = (json['scene'] as int).clamp(0, 3);
  }
}

/// Each mode has an independent run. The event log is the portable save.
/// Snapshots stay in memory only to make undo immediate.
class Run {
  Run(Recipe recipe) : this._(recipe, 2);
  Run._(this.recipe, this._layout)
    : puzzle = recipe.build(legacy: _layout == 1);

  /// Practice is never entered into a profile's campaign slot.
  Run.practice()
    : recipe = const Recipe(Mode.campaign, 1),
      _layout = null,
      puzzle = firstBoard() {
    tutorial = 0;
  }

  final Recipe recipe;
  final int? _layout;
  bool get legacy => _layout == 1;
  final Puzzle puzzle;
  late Position position = puzzle.start();
  final _history = <(Play, Position)>[];
  int elapsedMs = 0, assists = 0;
  int _reviveAt = -1;
  List<double>? view;
  int tutorial = -1;
  Mode get mode => recipe.mode;
  bool get revived => _reviveAt >= 0;
  bool get canUndo => _history.length > math.max(0, _reviveAt) && !ended;
  bool get started => _history.isNotEmpty || elapsedMs > 0;
  late final int par = solve(puzzle.start())!.where((a) => !a.waiting).length;
  int get moveLimit => par + (recipe.stage < 45 ? 1 : 0) + (revived ? 3 : 0);
  int get movesLeft => moveLimit - position.moves;
  int get timeLimit => (15 + par * 4 + (revived ? 45 : 0)) * 1000;
  int get remainingMs => math.max(0, timeLimit - elapsedMs);
  int get secondsLeft => (remainingMs + 999) ~/ 1000;
  bool get failed =>
      !position.won &&
      (position.lost ||
          mode == Mode.timed && remainingMs == 0 ||
          mode == Mode.limited && movesLeft <= 0);
  bool get ended => position.won || failed;
  int get rating =>
      1 +
      (position.hearts == puzzle.hearts && !revived ? 1 : 0) +
      (assists == 0 && !revived ? 1 : 0);

  Turn play(Play action) {
    if (ended) throw StateError('The run is over.');
    final turn = position.play(action);
    _history.add((action, position));
    position = turn.after;
    // A complete idle circuit returns to the same state. Bound the save size
    // even if the player keeps tapping Wait.
    final length = puzzle.patrol.length;
    if (action.waiting &&
        length > 0 &&
        _history.length - math.max(0, _reviveAt) >= length &&
        _history.reversed.take(length).every((h) => h.$1.waiting)) {
      _history.removeRange(_history.length - length, _history.length);
    }
    return turn;
  }

  Play undo() {
    if (!canUndo) throw StateError('No move to undo.');
    final (action, old) = _history.removeLast();
    position = old;
    return action;
  }

  void _revive() {
    if (revived || position.won) throw StateError('Invalid continue.');
    // A delayed timer callback can arrive after the deadline. Start the
    // extension at the deadline so the full extra time is available.
    if (mode == Mode.timed) elapsedMs = math.min(elapsedMs, timeLimit);
    _reviveAt = _history.length;
    position = position.refill();
  }

  Json toJson() => {
    // Each mode can still be running a different generation of its board.
    'layout': _layout ?? (throw StateError('Practice has no save slot.')),
    'mode': mode.name,
    'number': recipe.number,
    'elapsed': elapsedMs,
    'assists': assists,
    'revive': _reviveAt,
    'view': view,
    'tutorial': tutorial,
    'history': [
      for (final (a, _) in _history) [a.id, a.tip, a.cut],
    ],
  };

  factory Run.read(Json value, {bool? originalSave}) {
    // V1 saved a board when it was selected. Keep it even with no moves:
    // the camera, assists or lesson step can already have changed.
    // A newer save must have a layout marker for every board.
    final unversioned = !value.containsKey('layout');
    final layout = unversioned ? 1 : value['layout'];
    if (originalSave != null && originalSave != unversioned ||
        layout != 1 && layout != 2) {
      throw const FormatException('Invalid layout');
    }
    final mode = Mode.values.byName(value['mode']);
    final number = value['number'] as int;
    if (number < 1 || mode == Mode.campaign && number > campaignLength) {
      throw const FormatException('Invalid stage');
    }
    final run = Run._(Recipe(mode, number), layout);
    final history = value['history'] as List;
    final revive = value['revive'] as int;
    if (history.length > 2000 || revive > history.length || revive < -1) {
      throw const FormatException('Invalid history');
    }
    for (var i = 0; i <= history.length; i++) {
      if (i == revive) run._revive();
      if (i < history.length) {
        final a = history[i] as List;
        run.play(Play(a[0], a[1], a[2]));
      }
    }
    run.elapsedMs = math.max(0, value['elapsed'] as int);
    run.assists = value['assists'];
    if (run.legacy && mode == Mode.campaign && number == 1) {
      run.tutorial = (value['tutorial'] as int).clamp(-1, 2);
    }
    final view = (value['view'] as List?)?.cast<num>();
    if (view != null && view.length == 5 && view.every((v) => v.isFinite)) {
      run.view = [
        view[0].toDouble() % (2 * math.pi),
        view[1].toDouble().clamp(-math.pi / 2, math.pi / 2),
        view[2].toDouble().clamp(.8, 3),
        view[3].toDouble().clamp(-1, 1),
        view[4].toDouble().clamp(-1, 1),
      ];
    }
    return run;
  }
}

enum Track { collection, season, race }

typedef Payout = ({int stars, int coins, int gems, bool first});

class Profile {
  Profile();
  Options options = Options();
  final runs = <Mode, Run>{};
  Run? get last => runs.isEmpty ? null : runs.values.last;
  final stars = List.filled(campaignLength, 0);
  final records = List.filled(Mode.values.length, 0);
  int coins = 40,
      cuts = 2,
      streak = 0,
      bestStreak = 0,
      trophies = 0,
      lastDaily = 0;
  int month = 0, week = 0, raceBest = 0, raceGoal = 5;
  final earned = List.filled(Track.values.length, 0);
  final claimed = List.filled(Track.values.length, 0);
  final skins = <int>{0}, scenes = <int>{0};
  bool welcomed = false, taught = false;
  final seen = <int>{};

  int get completed => stars.where((s) => s > 0).length;
  int get unlocked => math.min(completed + 1, campaignLength);
  int get rank => math.min(4, trophies ~/ 40);

  /// Use civil dates. A daylight saving change must not change the week.
  void calendar(DateTime now) {
    final key = dayKey(now) ~/ 100;
    final monday = dayKey(
      DateTime.utc(now.year, now.month, now.day - (now.weekday - 1)),
    );
    if (month != key) {
      month = key;
      earned[Track.season.index] = claimed[Track.season.index] = 0;
    }
    if (week != monday) {
      final i = Track.race.index;
      raceBest = math.max(raceBest, earned[i]);
      raceGoal = (raceBest + 1).clamp(5, 50);
      week = monday;
      earned[i] = claimed[i] = 0;
    }
  }

  int goal(Track t) => switch (t) {
    Track.collection => (claimed[t.index] + 1) * 10,
    Track.season => (claimed[t.index] + 1) * 5,
    Track.race => raceGoal,
  };
  bool finished(Track t) => t == Track.race && claimed[t.index] > 0;
  bool ready(Track t) => !finished(t) && earned[t.index] >= goal(t);
  bool get hasReward => Track.values.any(ready);
  int bonus(Track t) => switch (t) {
    Track.collection => 25,
    Track.season => 40,
    Track.race => 80,
  };
  void claim(Track t) {
    if (!ready(t)) return;
    claimed[t.index]++;
    coins += bonus(t);
    if (t != Track.collection) cuts++;
  }

  Run enter(Recipe recipe, {bool restart = false}) {
    if (recipe.mode == Mode.campaign &&
        (recipe.number < 1 || recipe.number > unlocked)) {
      throw StateError('Level locked.');
    }
    final current = runs[recipe.mode];
    final resume =
        !restart && current != null && current.recipe.number == recipe.number;
    final run = resume ? current : Run(recipe);
    runs
      ..remove(recipe.mode)
      ..[recipe.mode] = run;
    return run;
  }

  void finishLesson(Run run) {
    run.tutorial = -1;
    if (runs[run.mode] == run) taught = true;
  }

  bool revive(Run run) {
    if (runs[run.mode] != run || !run.failed || run.revived || coins < 25) {
      return false;
    }
    coins -= 25;
    run._revive();
    return true;
  }

  Turn play(Run run, Play action) {
    if (action.cut && (runs[run.mode] != run || cuts == 0 || action.waiting)) {
      throw StateError('No cutter.');
    }
    final turn = run.play(action);
    if (action.cut) {
      cuts--;
      run.assists++;
    }
    return turn;
  }

  void undo(Run run) {
    if (run.undo().cut && runs[run.mode] == run) {
      cuts++;
      run.assists--;
    }
  }

  Payout win(Run run, DateTime now) {
    final mode = run.mode, n = run.recipe.number;
    if (!run.position.won || runs[mode] != run) {
      throw StateError('Invalid win.');
    }
    calendar(now);
    runs.remove(mode);
    final rating = run.rating;
    final first = switch (mode) {
      Mode.campaign => stars[n - 1] == 0,
      Mode.daily => lastDaily != n,
      _ => records[mode.index] < n,
    };
    if (mode == Mode.campaign) stars[n - 1] = math.max(stars[n - 1], rating);
    if (mode == Mode.daily) {
      if (first) records[mode.index]++;
      lastDaily = n;
    } else {
      records[mode.index] = math.max(records[mode.index], n);
    }
    streak++;
    bestStreak = math.max(bestStreak, streak);
    final gems = run.puzzle.arrows.where((a) => a.gem).length;
    earned[Track.collection.index] += gems;
    earned[Track.race.index]++;
    earned[Track.season.index]++;
    final payout =
        (first ? 10 + rating * 3 : 4) +
        (streak % 3 == 0 ? 15 : 0) +
        (mode == Mode.daily && first ? 35 : 0);
    if (streak % 3 == 0) cuts++;
    coins += payout;
    trophies += first ? rating : 1;
    return (stars: rating, coins: payout, gems: gems, first: first);
  }

  Json toJson() => {
    'options': options.toJson(),
    'coins': coins,
    'cuts': cuts,
    'streak': streak,
    'best': bestStreak,
    'trophies': trophies,
    'stars': stars,
    'records': records,
    'skins': skins.toList(),
    'scenes': scenes.toList(),
    'daily': lastDaily,
    'month': month,
    'week': week,
    'raceBest': raceBest,
    'raceGoal': raceGoal,
    'earned': earned,
    'claimed': claimed,
    'welcomed': welcomed,
    'taught': taught,
    'seen': seen.toList(),
    'runs': [for (final r in runs.values) r.toJson()],
  };

  Profile.read(Json data, {bool? originalSave}) {
    final original = originalSave ?? !data.containsKey('welcomed');
    options = Options.read(data['options']);
    coins = data['coins'];
    cuts = data['cuts'];
    streak = data['streak'];
    bestStreak = data['best'];
    trophies = data['trophies'];
    lastDaily = data['daily'];
    month = data['month'];
    week = data['week'];
    raceBest = data['raceBest'];
    raceGoal = data['raceGoal'];
    taught = data['taught'];
    void read(List<int> into, String key) {
      final list = (data[key] as List).cast<int>();
      if (list.length != into.length || list.any((i) => i < 0)) {
        throw FormatException('Invalid $key');
      }
      into.setAll(0, list);
    }

    read(stars, 'stars');
    read(records, 'records');
    read(earned, 'earned');
    read(claimed, 'claimed');
    if (stars.any((i) => i > 3) ||
        coins < 0 ||
        cuts < 0 ||
        trophies < 0 ||
        raceGoal < 1) {
      throw const FormatException('Invalid progress');
    }
    skins.addAll((data['skins'] as List).cast<int>());
    scenes.addAll((data['scenes'] as List).cast<int>());
    seen.addAll((data['seen'] as List).cast<int>());
    for (final value in data['runs']) {
      final run = Run.read(value, originalSave: original);
      if (!run.position.won) runs[run.mode] = run;
    }
    // A background save before a first-time player chooses an action must
    // leave the welcome screen pending. Only infer progress in v1 profiles.
    welcomed = original
        ? taught ||
              runs.isNotEmpty ||
              completed > 0 ||
              records.any((n) => n > 0)
        : data['welcomed'] as bool;
  }
}

/// Alternate two files. Flush to a temporary file before replacing a slot.
/// Serialize writes so an older move can never replace a newer snapshot.
class SaveStore {
  SaveStore(this.directory);
  final Directory directory;
  int _revision = 0;
  Future<void> _pending = Future.value();
  File _slot(int n) => File('${directory.path}/flitfold-${n % 2}.json');

  Future<Profile> load() async {
    final candidates = <Json>[];
    for (var i = 0; i < 2; i++) {
      final file = _slot(i);
      if (!await file.exists()) continue;
      try {
        // Invalid UTF-8 is a damaged slot too. The other one may still work.
        final map = jsonDecode(utf8.decode(await file.readAsBytes()));
        if (map is Json &&
            (map['v'] == 1 || map['v'] == 2) &&
            map['revision'] is int) {
          candidates.add(map);
        }
      } on FormatException {
        continue;
      }
    }
    candidates.sort((a, b) => (b['revision'] as int).compareTo(a['revision']));
    for (final data in candidates) {
      try {
        final p = Profile.read(data['data'], originalSave: data['v'] == 1);
        _revision = data['revision'];
        return p;
      } on Object {
        continue;
      }
    }
    return Profile();
  }

  Future<void> save(Profile profile) {
    final revision = ++_revision;
    final json = jsonEncode({
      'v': 2,
      'revision': revision,
      'data': profile.toJson(),
    });
    final current = _pending.then((_) async {
      await directory.create(recursive: true);
      final dest = _slot(revision);
      final temp = File('${dest.path}.tmp');
      await temp.writeAsString(json, flush: true);
      await temp.rename(dest.path);
    });
    _pending = current.catchError((Object _) {});
    return current;
  }
}
