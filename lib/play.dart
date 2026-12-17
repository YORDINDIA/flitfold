import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'art.dart';
import 'audio.dart';
import 'board.dart';
import 'game.dart';
import 'levels.dart';
import 'save.dart';
import 'ui.dart';

class PlayRoom extends StatefulWidget {
  const PlayRoom({
    super.key,
    required this.profile,
    required this.run,
    required this.save,
    required this.optionsChanged,
    required this.home,
    required this.restart,
    required this.next,
    required this.practice,
  });
  final Profile profile;
  final Run run;
  final VoidCallback save, optionsChanged, home, restart, next;
  final bool practice;

  @override
  State<PlayRoom> createState() => _PlayRoomState();
}

enum _Menu { pause, settings, rules, discovery, restart, win, fail }

enum _Rule {
  heads(
    Icons.open_in_full_rounded,
    'Extra heads',
    'Tap near the head that has a clear path. The whole arrow leaves.',
  ),
  chain(
    Icons.bolt_rounded,
    'Chain reactions',
    'A bolt marks a linked arrow. Remove its last blocker and it launches for free.',
  ),
  edge(
    Icons.turn_right_rounded,
    'Gold edges',
    'A path crosses a gold edge onto the next face. Hold an arrow to check the full route.',
  ),
  fold(
    Icons.layers_rounded,
    'Folded paths',
    'Some arrows cover two faces. Follow the same color around an edge to find the head.',
  ),
  stop(
    Icons.radio_button_checked,
    'Red stops',
    'The arrow parks on the red ring. Launch it again to clear it.',
  ),
  turn(
    Icons.assistant_direction_rounded,
    'Blue turns',
    'At a blue tile the arrow turns in the direction shown.',
  ),
  fork(
    Icons.alt_route_rounded,
    'Three exits',
    'A middle head gives you a third route. Tap the head you want.',
  ),
  snake(
    Icons.route_rounded,
    'Moving guard',
    'The purple guard advances after a safe move. Use Wait to move it one step for free.',
  ),
  precision(
    Icons.favorite_rounded,
    'One heart',
    'Levels 100 and 200 allow no mistakes. Hold to check the path. Slide away to cancel.',
  );

  const _Rule(this.icon, this.title, this.body);
  final IconData icon;
  final String title, body;
}

class _PlayRoomState extends State<PlayRoom> with WidgetsBindingObserver {
  Profile get profile => widget.profile;
  Options get options => profile.options;
  Run get run => widget.run;
  Position get state => run.position;
  bool get lesson => run.tutorial >= 0;
  final board = GlobalKey<BoardViewState>();
  final clock = Stopwatch();
  int clockBase = 0;
  Timer? ticker, clearNote;
  String? note;
  bool armed = false, zooming = false;
  Play? preview;
  _Menu? overlay;
  Payout? prize;
  late final List<_Rule> discoveries;
  late final Orbit initial;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final saved = run.view;
    initial = saved == null
        ? const Orbit()
        : Orbit(
            yaw: saved[0],
            pitch: saved[1],
            zoom: saved[2],
            pan: Offset(saved[3], saved[4]),
          );
    final p = run.puzzle;
    discoveries = [
      if (p.arrows.any((a) => a.tips.length > 1)) _Rule.heads,
      if (p.arrows.any((a) => a.relay)) _Rule.chain,
      if (p.seams.isNotEmpty) _Rule.edge,
      if (p.arrows.any((a) => a.cells.first.side != a.cells.last.side))
        _Rule.fold,
      if (p.stops.isNotEmpty) _Rule.stop,
      if (p.turns.isNotEmpty) _Rule.turn,
      if (p.arrows.any((a) => a.tips.length == 3)) _Rule.fork,
      if (p.patrol.isNotEmpty) _Rule.snake,
      if (p.hearts == 1) _Rule.precision,
    ]..removeWhere((r) => profile.seen.contains(r.index));
    if (run.failed) {
      overlay = _Menu.fail;
    } else if (discoveries.isNotEmpty) {
      overlay = _Menu.discovery;
    } else {
      _startClock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock.stop();
    ticker?.cancel();
    clearNote?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    if (overlay == null && !run.ended) _pause();
    widget.save();
  }

  void _startClock() {
    if (run.mode != Mode.timed || clock.isRunning || run.ended) return;
    clockBase = run.elapsedMs;
    clock
      ..reset()
      ..start();
    ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _readClock(timer.tick * 1000));
      if (run.failed || timer.tick % 5 == 0) widget.save();
    });
  }

  void _readClock([int atLeast = 0]) {
    if (!clock.isRunning || run.ended) return;
    run.elapsedMs = math.max(
      run.elapsedMs,
      clockBase + math.max(atLeast, clock.elapsedMilliseconds),
    );
    if (run.failed) _fail();
  }

  void _stopClock() {
    clock.stop();
    ticker?.cancel();
  }

  void _fail() {
    _stopClock();
    sound.play(Cue.fail);
    profile.streak = 0;
    overlay = _Menu.fail;
    preview = null;
    armed = false;
  }

  void _pause([_Menu menu = _Menu.pause]) {
    if (run.ended) return;
    board.currentState?.cancelGesture();
    _readClock();
    _stopClock();
    setState(() {
      armed = false;
      note = null;
      if (!run.failed) overlay = menu;
    });
    widget.save();
  }

  void _resume() {
    if (overlay == _Menu.discovery) {
      profile.seen.addAll(discoveries.map((r) => r.index));
      widget.save();
    }
    setState(() => overlay = null);
    _startClock();
  }

  void _back() {
    switch (overlay) {
      case null:
        _pause();
      case _Menu.pause:
        _resume();
      case _Menu.settings || _Menu.rules:
        setState(() => overlay = _Menu.pause);
      case _Menu.discovery || _Menu.restart:
        _resume();
      case _Menu.win || _Menu.fail:
        widget.home();
    }
  }

  void _note(String text) {
    clearNote?.cancel();
    setState(() => note = text);
    clearNote = Timer(const Duration(milliseconds: 2300), () {
      if (mounted) setState(() => note = null);
    });
  }

  void _finishLesson() {
    if (widget.practice) {
      widget.next();
    } else {
      setState(() => profile.finishLesson(run));
      widget.save();
      _note('Clear the other arrows on all six faces.');
    }
  }

  void _tap(Play action) {
    if (overlay != null || run.ended) return;
    // Another tap can arrive before the first move has been painted.
    if (!action.waiting && !state.pieces.containsKey(action.id)) return;
    _readClock();
    if (run.failed) {
      setState(() {});
      widget.save();
      return;
    }
    if (lesson) {
      if (action.id != run.tutorial || run.tutorial == 2) return;
      if (run.tutorial == 1 && (zooming || preview != action)) {
        _note('Hold the marked arrow until its path appears.');
        return;
      }
      run.tutorial++;
    }
    if (armed && !action.waiting) action = Play(action.id, action.tip, true);
    final turn = profile.play(run, action);
    board.currentState?.animate(turn);
    note = null;
    armed = false;
    preview = null;
    if (state.won) {
      _stopClock();
      sound.play(Cue.win);
      prize = profile.win(run, DateTime.now());
      overlay = _Menu.win;
    } else if (run.failed) {
      _fail();
    } else if (turn.hit) {
      sound.play(Cue.block);
      final face = turn.flights.first.trace.route.last.$1.side;
      _note('Blocked on the ${face.name} face. One heart lost.');
    } else if (turn.flights.length > 1) {
      sound.play(Cue.chain);
      _note('Chain! ${turn.flights.length} arrows in one move.');
    } else if (turn.flights.isNotEmpty &&
        turn.flights.first.trace.outcome == Outcome.park) {
      sound.play(Cue.hint);
      _note('Parked. Tap the arrow again to launch.');
    } else {
      sound.play(action.waiting ? Cue.tap : Cue.escape);
    }
    setState(() {});
    if (!widget.practice) widget.save();
  }

  void _hint() {
    sound.play(Cue.hint);
    final move = hint(state);
    if (move == null) return;
    if (move.waiting) {
      _note('Tap Wait to open the next path.');
    } else {
      armed = false;
      board.currentState?.focus(move);
      _note('Use the marked head.');
    }
    run.assists++;
    widget.save();
  }

  void _undo() {
    if (!run.canUndo) return;
    sound.play(Cue.undo);
    setState(() {
      profile.undo(run);
      armed = false;
      note = null;
      preview = null;
    });
    widget.save();
  }

  void _orbit(Orbit view) {
    run.view = [view.yaw, view.pitch, view.zoom, view.pan.dx, view.pan.dy];
    if (!widget.practice) widget.save();
  }

  void _inspect(Play? action, bool pinch) {
    if (action != null && !pinch) sound.play(Cue.tap);
    setState(() {
      preview = action;
      zooming = pinch;
    });
  }

  String get _status {
    if (state.won) return 'All six faces clear!';
    if (run.failed) return 'Try again or return home.';
    if (zooming) return 'Full path shown. Lift both fingers.';
    if (armed) return 'Tap an arrow to cut it. Tap Cut to cancel.';
    if (preview != null && state.pieces.containsKey(preview!.id)) {
      final trace = state.trace(state.pieces[preview!.id]!, preview!.tip);
      if (trace.blocked) {
        return 'Blocked on ${trace.route.last.$1.side.name}. Slide away to cancel.';
      }
      if (trace.outcome == Outcome.park) {
        return 'Lift to park. Slide away to cancel.';
      }
      return 'Clear. Lift to launch or slide away to cancel.';
    }
    if (note != null) return note!;
    if (lesson) {
      return const [
        'Tap the marked arrow to launch it.',
        'Hold the marked arrow. Lift to launch.',
        'Drag the cube to see the other faces.',
      ][run.tutorial];
    }
    if (state.pieces.length <= 3) return 'Rotate to find the last arrows.';
    if (MediaQuery.sizeOf(context).shortestSide <= 340) {
      return 'Pinch to zoom  •  Hold to preview';
    }
    return 'Drag to rotate  •  Hold to preview';
  }

  String get _limit {
    if (widget.practice) return 'Practice';
    if (run.mode == Mode.timed) {
      final t = run.secondsLeft;
      return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
    }
    if (run.mode == Mode.limited) return '${run.movesLeft} moves';
    return run.legacy ? 'Classic' : run.recipe.difficulty;
  }

  Widget _stats({bool vertical = false, bool compact = false}) {
    final hearts = Semantics(
      label: '${state.hearts} hearts',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < run.puzzle.hearts; i++)
            Icon(
              Icons.favorite_rounded,
              size: compact && !vertical ? 20 : 24,
              color: i < state.hearts ? coral : const Color(0x55335683),
              shadows: const [
                Shadow(
                  color: Colors.white,
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
            ),
        ],
      ),
    );
    final count = Text('${state.pieces.length} left', style: label(16, navy));
    final limit = Text(
      _limit,
      style: label(
        15,
        run.mode == Mode.timed && run.secondsLeft <= 10 ? coral : navy,
      ),
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: vertical || compact ? 10 : 17,
        vertical: compact ? 5 : 9,
      ),
      decoration: BoxDecoration(
        color: const Color(0xeffaffff),
        borderRadius: BorderRadius.circular(24),
      ),
      child: vertical
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                hearts,
                const SizedBox(height: 5),
                count,
                if (!compact ||
                    run.mode == Mode.limited ||
                    run.mode == Mode.timed)
                  FittedBox(fit: BoxFit.scaleDown, child: limit),
              ],
            )
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  hearts,
                  SizedBox(width: compact ? 7 : 14),
                  count,
                  Container(
                    width: 1,
                    height: 15,
                    color: const Color(0x44345b87),
                    margin: EdgeInsets.symmetric(horizontal: compact ? 7 : 14),
                  ),
                  limit,
                ],
              ),
            ),
    );
  }

  Widget _tools(bool wide, double space) {
    final snake = state.snake.isNotEmpty;
    final slot = space / (snake ? 5 : 4);
    final size = math.min(
      56.0,
      math.min(slot, math.max(48.0, slot - (wide ? 19 : 9))),
    );
    Widget key(
      IconData icon,
      String text,
      VoidCallback? action, {
      Color? color,
      String? badge,
    }) => ToolButton(
      icon,
      text,
      action,
      caption: !wide || space >= (snake ? 390 : 340),
      size: size,
      tint: color ?? navy,
      fill: armed && text == 'Cut' ? gold : snow,
      badge: badge,
    );
    final tools = [
      key(Icons.undo_rounded, 'Undo', !lesson && run.canUndo ? _undo : null),
      key(
        Icons.lightbulb_rounded,
        'Hint',
        lesson ? null : _hint,
        color: const Color(0xffeb9200),
      ),
      if (snake)
        key(
          Icons.skip_next_rounded,
          'Wait',
          () => _tap(const Play.wait()),
          color: const Color(0xffa532aa),
        ),
      key(
        Icons.content_cut_rounded,
        'Cut',
        lesson || profile.cuts == 0
            ? null
            : () {
                setState(() {
                  armed = !armed;
                  note = null;
                });
              },
        color: const Color(0xff147c80),
        badge: '${profile.cuts}',
      ),
      key(Icons.replay_rounded, 'Restart', () => _pause(_Menu.restart)),
    ];
    final toolbar = wide
        ? Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: tools,
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [for (final tool in tools) Expanded(child: tool)],
          );
    return Stack(
      alignment: Alignment.center,
      children: [
        Visibility(
          visible: preview == null,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: toolbar,
        ),
        if (preview != null && state.pieces.containsKey(preview!.id))
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 4 : 12,
                vertical: wide ? 10 : 0,
              ),
              child: RouteStrip(state, preview!, vertical: wide),
            ),
          ),
      ],
    );
  }

  Widget _message({bool wide = false}) {
    final tint = options.night
        ? const Color(0xff19355e)
        : const Color(0xf3f9ffff);
    return Center(
      child: Container(
        constraints: BoxConstraints(maxWidth: wide ? 160 : 450),
        padding: EdgeInsets.symmetric(horizontal: wide ? 8 : 13, vertical: 8),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                _status,
                textAlign: TextAlign.center,
                style: label(wide ? 13 : 15, ink(context)),
              ),
            ),
            if (lesson && !wide && preview == null)
              TextButton(
                onPressed: _finishLesson,
                child: Text(
                  'Skip',
                  style: label(14, options.night ? gold : skyBlue),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final boardView = BoardView(
      key: board,
      position: state,
      initial: initial,
      style: finish(options),
      onPlay: _tap,
      onPreview: _inspect,
      onOrbit: _orbit,
      sensitivity: options.sensitivity,
      onRotate: () {
        if (run.tutorial == 2) _finishLesson();
      },
      highlight: run.tutorial == 0 || run.tutorial == 1
          ? Play(run.tutorial)
          : null,
    );
    final title = lesson
        ? 'Tutorial ${run.tutorial + 1}/3'
        : runName(run.recipe);
    final pause = ToolButton(Icons.pause_rounded, 'Pause', _pause);
    final reset = ToolButton(
      Icons.center_focus_strong_rounded,
      'Reset view',
      () => board.currentState?.reset(),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (ok, result) {
        if (!ok) _back();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            child: ExcludeSemantics(
              excluding: overlay != null,
              child: IgnorePointer(
                ignoring: overlay != null,
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final w = bounds.maxWidth, h = bounds.maxHeight;
                    if (w > h * 1.17) {
                      return Row(
                        children: [
                          SizedBox(
                            width: math.min(166, w * .255),
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 10,
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [pause, reset],
                                  ),
                                  const SizedBox(height: 8),
                                  Lettering(title, size: 26),
                                  _stats(vertical: true, compact: h < 350),
                                  const SizedBox(height: 10),
                                  _message(wide: true),
                                  if (lesson)
                                    TextButton(
                                      onPressed: _finishLesson,
                                      child: const Lettering('Skip', size: 17),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          Expanded(child: boardView),
                          SizedBox(width: 85, child: _tools(true, h)),
                        ],
                      );
                    }
                    // Leave room to see the entire face on shorter phones.
                    // Keep these heights independent of the active preview
                    // so a hold never moves the arrow under the player's hand.
                    final compact = h < 620;
                    return Column(
                      children: [
                        Padding(
                          padding: compact
                              ? const EdgeInsets.fromLTRB(9, 2, 9, 0)
                              : const EdgeInsets.fromLTRB(18, 9, 18, 0),
                          child: Row(
                            children: [
                              pause,
                              Expanded(
                                child: compact
                                    ? Column(
                                        children: [
                                          Lettering(title, size: 25),
                                          const SizedBox(height: 3),
                                          _stats(compact: true),
                                        ],
                                      )
                                    : Lettering(title, size: 34),
                              ),
                              reset,
                            ],
                          ),
                        ),
                        if (!compact) ...[const SizedBox(height: 8), _stats()],
                        Expanded(child: boardView),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: SizedBox(
                            height:
                                (lesson ? 78 : 62) +
                                math.max(
                                      0,
                                      MediaQuery.textScalerOf(context)
                                              .scale(15) -
                                          15,
                                    ) *
                                    4,
                            child: _message(),
                          ),
                        ),
                        SizedBox(height: compact ? 7 : h * .032),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 450),
                          child: _tools(false, w),
                        ),
                        SizedBox(height: compact ? 6 : h * .026),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          if (overlay != null) _reveal(overlay!),
        ],
      ),
    );
  }

  Widget _reveal(_Menu menu) {
    final win = menu == _Menu.win;
    final result = win || menu == _Menu.fail;
    if (MediaQuery.disableAnimationsOf(context)) return _sheet(menu);
    return TweenAnimationBuilder<double>(
      key: ValueKey(menu),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(
        milliseconds: win
            ? 1580
            : result
            ? 510
            : 155,
      ),
      child: _sheet(menu),
      builder: (context, t, child) {
        final shown = win
            ? ((t - .19) * 6.5).clamp(0.0, 1.0)
            : result
            ? ((t - .52) * 2.1).clamp(0.0, 1.0)
            : t;
        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              ignoring: shown < .85,
              child: Opacity(
                opacity: shown,
                child: Transform.scale(
                  scale: 1 + .085 * (Curves.easeOutBack.transform(shown) - 1),
                  child: child,
                ),
              ),
            ),
            if (win && t < 1)
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(painter: Celebration((t - .23) / .77)),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _sheet(_Menu menu) {
    final noNext =
        run.mode == Mode.daily ||
        run.mode == Mode.campaign && run.recipe.number == campaignLength;
    final title = switch (menu) {
      _Menu.pause => 'Paused',
      _Menu.restart => 'Restart?',
      _Menu.fail =>
        state.lost
            ? 'Out of hearts'
            : run.mode == Mode.timed
            ? 'Time is up'
            : 'Out of moves',
      _Menu.settings => 'Settings',
      _Menu.rules => 'How to play',
      _Menu.discovery => 'New on this board',
      _Menu.win =>
        run.mode == Mode.campaign && noNext
            ? 'Campaign clear!'
            : 'Board clear!',
    };
    Widget text(String s) =>
        Text(s, style: label(16, ink(context)), textAlign: TextAlign.center);
    Widget rules(Iterable<_Rule> list) => Column(
      children: [
        for (final r in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(r.icon, size: 28, color: options.night ? gold : skyBlue),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.title, style: display(19, ink(context))),
                      const SizedBox(height: 3),
                      Text(r.body, style: label(14, ink(context))),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    final exit = ActionButton(
      widget.practice ? 'Exit tutorial' : 'Home',
      widget.home,
      icon: Icons.home_rounded,
    );
    const gap = SizedBox(height: 12);
    final content = switch (menu) {
      _Menu.pause => <Widget>[
        text(
          widget.practice
              ? 'Practice  •  Step ${run.tutorial + 1} of 3'
              : '${runName(run.recipe)}  •  ${state.pieces.length} arrows left',
        ),
        if (run.legacy) ...[
          gap,
          text('Classic board. Restart to play the harder layout.'),
        ],
        gap,
        ActionButton(
          'Resume',
          _resume,
          primary: true,
          icon: Icons.play_arrow_rounded,
        ),
        gap,
        ActionButton(
          'Settings',
          () => setState(() => overlay = _Menu.settings),
          icon: Icons.settings_rounded,
        ),
        gap,
        ActionButton(
          'How to play',
          () => setState(() => overlay = _Menu.rules),
          icon: Icons.help_rounded,
        ),
        gap,
        ActionButton(
          'Restart',
          () => setState(() => overlay = _Menu.restart),
          icon: Icons.replay_rounded,
        ),
        gap,
        exit,
      ],
      _Menu.restart => <Widget>[
        text(
          run.legacy
              ? 'Restart clears your moves and opens the harder layout.'
              : 'This clears your moves on this board.',
        ),
        gap,
        ActionButton('Keep playing', _resume, primary: true),
        gap,
        ActionButton(
          'Restart board',
          widget.restart,
          icon: Icons.replay_rounded,
        ),
      ],
      _Menu.rules => <Widget>[
        text(
          'Clear all six faces. Tap an arrow to launch it. A blocked path costs a heart.',
        ),
        gap,
        text(
          'Drag to rotate. Pinch to zoom. Hold to see a route. Lift to launch or slide away to cancel.',
        ),
        gap,
        text(
          'Earn a star for winning, one for full hearts and one for using no hints or cutters. A continue earns one star.',
        ),
        gap,
        rules(_Rule.values),
        ActionButton('Back', _back, primary: true),
      ],
      _Menu.discovery => <Widget>[
        rules(discoveries),
        ActionButton('Play', _resume, primary: true),
      ],
      _Menu.settings => <Widget>[
        SettingsList(options, widget.optionsChanged),
        gap,
        ActionButton('Back', _back, primary: true),
      ],
      _Menu.win => <Widget>[
        Stars(prize!.stars, size: 48),
        gap,
        text('${state.moves} moves  •  ${profile.streak} in a row'),
        gap,
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Coin(size: 26),
            const SizedBox(width: 5),
            Text('+${prize!.coins}', style: display(22, ink(context))),
            const SizedBox(width: 24),
            const Icon(Icons.diamond_rounded, color: skyBlue, size: 26),
            const SizedBox(width: 5),
            Text('+${prize!.gems}', style: display(22, ink(context))),
          ],
        ),
        gap,
        if (profile.streak % 3 == 0) ...[
          text('Streak bonus included. You earned a cutter.'),
          gap,
        ],
        if (!noNext) ...[
          ActionButton(
            run.mode == Mode.campaign ? 'Next level' : 'Next round',
            widget.next,
            primary: true,
            icon: Icons.play_arrow_rounded,
          ),
          gap,
        ],
        if (noNext) ActionButton('Home', widget.home, primary: true) else exit,
      ],
      _Menu.fail => <Widget>[
        text(
          run.legacy
              ? 'Try again to play the harder layout.'
              : '${state.pieces.length} arrows left. You can retry the same board.',
        ),
        gap,
        ActionButton(
          'Try again',
          widget.restart,
          primary: true,
          icon: Icons.refresh_rounded,
        ),
        gap,
        if (!run.revived) ...[
          ActionButton(
            'Continue for 25 coins',
            profile.coins >= 25
                ? () {
                    if (profile.revive(run)) {
                      widget.save();
                      _resume();
                    }
                  }
                : null,
          ),
          const SizedBox(height: 6),
          text('You have ${profile.coins} coins.'),
          gap,
        ],
        exit,
      ],
    };
    return ColoredBox(
      color: const Color(0x99091c3b),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            key: ValueKey(menu),
            padding: const EdgeInsets.all(18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 375),
              child: Panel(
                padding: 21,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(title, style: display(32, ink(context))),
                    ),
                    const SizedBox(height: 18),
                    ...content,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
