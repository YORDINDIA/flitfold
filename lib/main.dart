import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'art.dart';
import 'audio.dart';
import 'board.dart';
import 'game.dart';
import 'levels.dart';
import 'play.dart';
import 'save.dart';
import 'ui.dart';
import 'welcome.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final font in ['LilitaOne', 'Nunito']) {
      yield LicenseEntryWithLineBreaks([
        font,
      ], await rootBundle.loadString('assets/fonts/$font-OFL.txt'));
    }
  });
  SaveStore? store;
  Profile profile;
  try {
    final base = await getApplicationSupportDirectory();
    store = SaveStore(Directory('${base.path}/Flitfold'));
    profile = await store.load();
  } on Object {
    // Keep the local files intact if the OS denies storage or the disk is full.
    store = null;
    profile = Profile();
  }
  runApp(Flitfold(profile: profile, store: store, storageError: store == null));
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(sound.prepare(profile.options));
  });
}

enum PageId { guide, home, levels, modes, settings, shop, rewards, play }

class Flitfold extends StatefulWidget {
  const Flitfold({
    super.key,
    required this.profile,
    this.store,
    this.storageError = false,
  });
  final Profile profile;
  final SaveStore? store;
  final bool storageError;
  @override
  State<Flitfold> createState() => _FlitfoldState();
}

class _FlitfoldState extends State<Flitfold> with WidgetsBindingObserver {
  Profile get p => widget.profile;
  Options get o => p.options;
  PageId page = PageId.home;
  int chapter = 0;
  Run? game;
  PageId? practiceExit;
  late bool error = widget.storageError;
  late final sample = firstBoard().start();
  late final preview = const Recipe(Mode.campaign, 1).build().start();
  Recipe? pending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!p.welcomed) page = PageId.guide;
    p.calendar(DateTime.now());
  }

  @override
  void dispose() {
    sound.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    sound.sync(active: state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) {
      setState(() => p.calendar(DateTime.now()));
    } else if (page != PageId.play) {
      _save();
    }
  }

  Future<void> _save() async {
    if (widget.store == null) return;
    try {
      await widget.store!.save(p);
      if (mounted && error) setState(() => error = false);
    } on Object {
      if (mounted && !error) setState(() => error = true);
    }
  }

  void changed() {
    sound.sync();
    setState(() {});
    _save();
  }

  void go(PageId target) {
    setState(() {
      p.calendar(DateTime.now());
      pending = null;
      page = target;
      if (page == PageId.levels) chapter = (p.unlocked - 1) ~/ 20;
    });
  }

  void home() => go(PageId.home);

  void _leaveGuide() {
    if (p.welcomed) return go(PageId.settings);
    p.welcomed = true;
    home();
    _save();
  }

  void _firstLevel() {
    p.welcomed = true;
    open(const Recipe(Mode.campaign, 1));
  }

  void _practice() {
    // Restarting a lesson must retain its original exit and completion paths.
    if (page != PageId.play) {
      practiceExit = p.welcomed ? PageId.settings : PageId.home;
      p.welcomed = true;
    }
    game = Run.practice();
    page = PageId.play;
    changed();
  }

  void _next() {
    switch (practiceExit) {
      case PageId.home:
        _firstLevel();
      case PageId.settings:
        go(PageId.settings);
      default:
        open(Recipe(game!.mode, game!.recipe.number + 1));
    }
  }

  void open(Recipe recipe, {bool restart = false, bool confirmed = false}) {
    final old = p.runs[recipe.mode];
    if (!confirmed &&
        old != null &&
        old.started &&
        !old.ended &&
        old.recipe.number != recipe.number) {
      setState(() => pending = recipe);
      return;
    }
    practiceExit = null;
    game = p.enter(recipe, restart: restart);
    page = PageId.play;
    pending = null;
    changed();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      brightness: o.night ? Brightness.dark : Brightness.light,
      colorSchemeSeed: skyBlue,
      fontFamily: 'Nunito',
      useMaterial3: true,
    );
    return MaterialApp(
      title: 'Flitfold',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Builder(
        builder: (context) {
          final playing = page == PageId.play;
          final noMotion = !o.motion || MediaQuery.disableAnimationsOf(context);
          final child = switch (page) {
            PageId.guide => Welcome(
              example: sample,
              style: finish(o),
              leave: _leaveGuide,
              play: p.welcomed ? null : _firstLevel,
              practice: _practice,
            ),
            PageId.home => _home(context),
            PageId.play => PlayRoom(
              key: ObjectKey(game),
              profile: p,
              run: game!,
              practice: practiceExit != null,
              save: _save,
              optionsChanged: changed,
              home: () => go(practiceExit ?? PageId.home),
              restart: practiceExit != null
                  ? _practice
                  : () => open(game!.recipe, restart: true),
              next: _next,
            ),
            _ => _menu(context),
          };
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: PopScope(
              canPop: playing || page == PageId.home,
              onPopInvokedWithResult: (ok, result) {
                if (ok || playing) return;
                if (pending != null) {
                  setState(() => pending = null);
                } else if (page == PageId.guide) {
                  _leaveGuide();
                } else {
                  home();
                }
              },
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: noMotion,
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.25),
                ),
                child: Scaffold(
                  backgroundColor: deep,
                  body: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: Valley(
                            night: o.night,
                            scene: o.scene,
                            quiet: playing,
                          ),
                        ),
                      ),
                      playing ? child : SafeArea(child: child),
                      if (pending != null) _newBoardPrompt(context, pending!),
                    ],
                  ),
                  bottomNavigationBar: error
                      ? Material(
                          color: coral,
                          child: SafeArea(
                            top: false,
                            child: TextButton(
                              onPressed: widget.store == null ? null : _save,
                              child: Text(
                                widget.store == null
                                    ? 'Storage unavailable. Progress is temporary.'
                                    : 'Save failed. Tap to retry.',
                                textAlign: TextAlign.center,
                                style: label(14, Colors.white),
                              ),
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _newBoardPrompt(BuildContext context, Recipe recipe) => ColoredBox(
    color: const Color(0x990c2344),
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Panel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Replace saved board?', style: display(26, ink(context))),
                const SizedBox(height: 12),
                Text(
                  'Starting ${runName(recipe)} will replace the unfinished board in this mode.',
                  textAlign: TextAlign.center,
                  style: label(16, ink(context)),
                ),
                const SizedBox(height: 18),
                ActionButton(
                  'Keep playing',
                  () => open(p.runs[recipe.mode]!.recipe),
                  primary: true,
                ),
                const SizedBox(height: 10),
                ActionButton(
                  'Start new board',
                  () => open(recipe, confirmed: true),
                ),
                TextButton(
                  onPressed: () => setState(() => pending = null),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _home(BuildContext context) {
    final latest = p.last;
    final selected = latest?.recipe ?? Recipe(Mode.campaign, p.unlocked);
    Widget top() => Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              onTap: () => go(PageId.shop),
              child: FittedBox(fit: BoxFit.scaleDown, child: Coins(p.coins)),
            ),
          ),
        ),
        ToolButton(
          o.sound ? Icons.volume_up_rounded : Icons.volume_off_rounded,
          o.sound ? 'Mute sounds' : 'Enable sounds',
          () {
            o.sound = !o.sound;
            changed();
          },
          size: 48,
        ),
        const SizedBox(width: 12),
        ToolButton(
          Icons.settings_rounded,
          'Settings',
          () => go(PageId.settings),
          size: 48,
        ),
      ],
    );
    Widget logo() => Transform.rotate(
      angle: -.055,
      child: const Lettering('Flitfold', size: 95, weight: .105),
    );
    Widget hero() => AspectRatio(
      aspectRatio: 1,
      child: BoardView(
        position: preview,
        style: BoardStyle(
          skin: o.skin,
          accessible: o.accessible,
          grid: false,
          night: o.night,
        ),
        sensitivity: o.sensitivity,
        onPlay: (_) => open(selected),
      ),
    );
    Widget play() => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 312),
      child: TileButton(
        color: gold,
        onTap: () => open(selected),
        name: latest == null ? 'Play' : 'Resume',
        height: 76,
        depth: 6,
        radius: 29,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.play_arrow_rounded, color: navy, size: 46),
                const SizedBox(width: 8),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      latest == null ? 'Play' : 'Resume',
                      style: display(31, navy),
                    ),
                    Text(runName(selected), style: label(15, navy)),
                  ],
                ),
                const SizedBox(width: 24),
              ],
            ),
          ),
        ),
      ),
    );
    Widget dock(double width) {
      final size = (width * .17).clamp(48.0, 63.0);
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: Row(
          children: <Widget>[
            ToolButton(
              Icons.map_rounded,
              'Levels',
              () => go(PageId.levels),
              tint: const Color(0xff2265dc),
              fill: snow,
              size: size,
              caption: true,
            ),
            ToolButton(
              Icons.sports_esports_rounded,
              'Modes',
              () => go(PageId.modes),
              tint: const Color(0xff922cca),
              fill: snow,
              size: size,
              caption: true,
            ),
            ToolButton(
              Icons.palette_rounded,
              'Shop',
              () => go(PageId.shop),
              tint: const Color(0xff039a82),
              fill: snow,
              size: size,
              caption: true,
            ),
            ToolButton(
              Icons.emoji_events_rounded,
              'Rewards',
              () => go(PageId.rewards),
              tint: const Color(0xffeb8919),
              fill: snow,
              size: size,
              caption: true,
              badge: p.hasReward ? '!' : null,
            ),
          ].map((button) => Expanded(child: button)).toList(),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, bounds) {
        final h = bounds.maxHeight, w = bounds.maxWidth;
        final wide = w > h * 1.2;
        if (wide) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      top(),
                      Expanded(child: Center(child: hero())),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Flexible(child: logo()),
                      play(),
                      dock(w * .46),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: EdgeInsets.fromLTRB(18, 8, 18, h * .035),
          child: Column(
            children: [
              top(),
              SizedBox(height: h * .012),
              Flexible(flex: 23, child: Center(child: logo())),
              Expanded(
                flex: 64,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: w * .037),
                    child: hero(),
                  ),
                ),
              ),
              SizedBox(height: h * .04),
              play(),
              SizedBox(height: h * .057),
              dock(w),
            ],
          ),
        );
      },
    );
  }

  Widget _menu(BuildContext context) {
    final title = switch (page) {
      PageId.levels => 'Levels',
      PageId.modes => 'Game modes',
      PageId.settings => 'Settings',
      PageId.rewards => 'Rewards',
      PageId.shop => 'Shop',
      _ => throw StateError('No menu'),
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          children: [
            ScreenHeader(
              title,
              home,
              trailing: page == PageId.shop || page == PageId.rewards
                  ? Coins(p.coins)
                  : null,
            ),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey(page),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                child: switch (page) {
                  PageId.levels => _levels(context),
                  PageId.modes => _modes(context),
                  PageId.shop => _shop(context),
                  PageId.rewards => _rewards(context),
                  _ => Panel(
                    child: SettingsList(
                      o,
                      changed,
                      guide: () => go(PageId.guide),
                      tutorial: _practice,
                    ),
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _levels(BuildContext context) {
    final first = chapter * 20 + 1;
    return Panel(
      child: Column(
        children: [
          Row(
            children: [
              ToolButton(
                Icons.chevron_left_rounded,
                'Previous chapter',
                chapter > 0 ? () => setState(() => chapter--) : null,
                fill: soft(context),
                size: 44,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      'Chapter ${chapter + 1}',
                      style: display(24, ink(context)),
                    ),
                    Text(
                      '${p.completed} of 200 clear',
                      style: label(14, ink(context)),
                    ),
                  ],
                ),
              ),
              ToolButton(
                Icons.chevron_right_rounded,
                'Next chapter',
                chapter < 9 ? () => setState(() => chapter++) : null,
                fill: soft(context),
                size: 44,
              ),
            ],
          ),
          const SizedBox(height: 18),
          GridView.count(
            crossAxisCount: 4,
            childAspectRatio: 1.01,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 9,
            mainAxisSpacing: 12,
            children: [
              for (var n = first; n < first + 20; n++) _level(context, n),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Start on Hard. Work up to Expert and Master. Levels 100 and 200 give you just one heart.',
            textAlign: TextAlign.center,
            style: label(14, ink(context)),
          ),
        ],
      ),
    );
  }

  Widget _level(BuildContext context, int n) {
    final locked = n > p.unlocked, current = p.unlocked == n;
    final saved = p.runs[Mode.campaign]?.recipe.number == n;
    final color = current ? navy : ink(context);
    return TileButton(
      onTap: locked ? null : () => open(Recipe(Mode.campaign, n)),
      name: locked ? 'Level $n locked' : 'Level $n',
      radius: 16,
      color: current ? gold : soft(context),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (locked) Icon(Icons.lock_rounded, color: color, size: 18),
            Text('$n', style: display(locked ? 17 : 26, color)),
            if (!locked && p.stars[n - 1] > 0) Stars(p.stars[n - 1], size: 15),
            if (saved || current)
              Text(saved ? 'Resume' : 'Play', style: label(12, color)),
          ],
        ),
      ),
    );
  }

  Widget _modes(BuildContext context) {
    Widget mode(Mode m, IconData icon, Color color, String detail) {
      final current = p.runs[m];
      final daily = m == Mode.daily;
      final n = daily
          ? dayKey(DateTime.now())
          : current?.recipe.number ?? (p.records[m.index] + 1);
      final status = daily
          ? p.lastDaily == n
                ? 'Solved today'
                : 'Today'
          : 'Round $n';
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TileButton(
          name: modeName(m),
          height: null,
          radius: 24,
          onTap: () => open(Recipe(m, n)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 18),
            child: Row(
              children: [
                Icon(icon, color: color, size: 38),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(modeName(m), style: display(23, ink(context))),
                      const SizedBox(height: 3),
                      Text(detail, style: label(14, ink(context))),
                      const SizedBox(height: 5),
                      Text(
                        current?.recipe.number == n
                            ? 'Resume  •  $status'
                            : status,
                        style: label(13, o.night ? gold : skyBlue),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: ink(context)),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        mode(
          Mode.daily,
          Icons.calendar_month_rounded,
          const Color(0xffec8b1a),
          'A new puzzle each day. Earn 35 extra coins.',
        ),
        mode(
          Mode.timed,
          Icons.timer_rounded,
          coral,
          'Clear the cube before time runs out.',
        ),
        mode(
          Mode.limited,
          Icons.adjust_rounded,
          skyBlue,
          'Plan each launch. Collisions use a move.',
        ),
        mode(
          Mode.endless,
          Icons.all_inclusive_rounded,
          mint,
          'Play a new board each round. Best round ${p.records.last}.',
        ),
      ],
    );
  }

  Widget _shop(BuildContext context) {
    const finishes = ['Porcelain', 'Honey', 'Midnight', 'Sea glass', 'Violet'];
    const skies = ['Glacier', 'Sunset', 'Lagoon', 'Lilac'];
    const tints = [
      snow,
      Color(0xffffce74),
      Color(0xff314374),
      Color(0xff5edad6),
      Color(0xffc5a5fc),
    ];
    const vistas = [skyBlue, Color(0xfff59c82), mint, Color(0xff997aea)];
    Widget item(String name, int price, Color color, int id, bool skin) {
      final inventory = skin ? p.skins : p.scenes;
      final owned = inventory.contains(id);
      final active = (skin ? o.skin : o.scene) == id;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x44083d72)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Icon(
                  skin ? Icons.view_in_ar_rounded : Icons.landscape_rounded,
                  color: skin && id != 2 ? navy : snow,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(name, style: label(16, ink(context)))),
            if (active)
              Icon(
                Icons.check_circle_rounded,
                color: o.night ? gold : mint,
                size: 32,
              )
            else
              TileButton(
                width: 95,
                height: 45,
                radius: 15,
                name: owned ? 'Use $name' : 'Unlock $name for $price coins',
                color: owned ? soft(context) : gold,
                onTap: !owned && p.coins < price
                    ? null
                    : () {
                        if (!owned) {
                          p.coins -= price;
                          inventory.add(id);
                        }
                        if (skin) {
                          o.skin = id;
                        } else {
                          o.scene = id;
                        }
                        changed();
                      },
                child: owned
                    ? Text('Use', style: label(15, ink(context)))
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Coin(size: 20),
                          const SizedBox(width: 7),
                          Text('$price', style: label(16, navy)),
                        ],
                      ),
              ),
          ],
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 170,
          child: CustomPaint(
            size: const Size(190, 170),
            painter: CubePainter(sample, const Orbit(), style: finish(o)),
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cube finish', style: display(24, ink(context))),
              const SizedBox(height: 8),
              for (var i = 0; i < finishes.length; i++)
                item(finishes[i], i * 35, tints[i], i, true),
              const SizedBox(height: 14),
              Text('Scenery', style: display(24, ink(context))),
              const SizedBox(height: 8),
              for (var i = 0; i < skies.length; i++)
                item(skies[i], i * 45, vistas[i], i, false),
              const SizedBox(height: 14),
              Text(
                'Cutters  •  ${p.cuts} left',
                style: display(23, ink(context)),
              ),
              const SizedBox(height: 5),
              Text(
                'A cutter removes one arrow, even when its path is blocked.',
                style: label(15, ink(context)),
              ),
              const SizedBox(height: 12),
              ActionButton(
                'Buy 2 for 30 coins',
                p.coins < 30
                    ? null
                    : () {
                        p.coins -= 30;
                        p.cuts += 2;
                        changed();
                      },
                primary: true,
                icon: Icons.content_cut_rounded,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _rewards(BuildContext context) {
    const names = ['Gem collection', 'Monthly pass', 'Weekly race'];
    const icons = [
      Icons.diamond_rounded,
      Icons.confirmation_number_rounded,
      Icons.flag_rounded,
    ];
    const leagues = ['Bronze', 'Silver', 'Gold', 'Platinum', 'Diamond'];
    Widget track(Track t) {
      final i = t.index;
      final goal = p.goal(t);
      final n = p.earned[i];
      final info = switch (t) {
        Track.collection =>
          'Clear arrows with a gold gem and finish the board.',
        Track.season => 'Win boards this month. Each prize includes a cutter.',
        Track.race =>
          'Beat your local target by Monday. Your best week has ${math.max(p.raceBest, n)} wins.',
      };
      return Padding(
        padding: const EdgeInsets.only(top: 13),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icons[i], size: 27, color: o.night ? gold : skyBlue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(names[i], style: display(22, ink(context))),
                  ),
                  Text('$n / $goal', style: label(15, ink(context))),
                ],
              ),
              const SizedBox(height: 8),
              Text(info, style: label(14, ink(context))),
              const SizedBox(height: 13),
              LinearProgressIndicator(
                value: (n / goal).clamp(0, 1),
                backgroundColor: soft(context),
                minHeight: 10,
                borderRadius: BorderRadius.circular(7),
                color: mint,
              ),
              const SizedBox(height: 12),
              if (p.ready(t))
                ActionButton(
                  'Claim ${p.bonus(t)} coins',
                  () {
                    p.claim(t);
                    changed();
                  },
                  primary: true,
                  height: 48,
                )
              else
                Row(
                  children: [
                    const Coin(size: 22),
                    const SizedBox(width: 6),
                    Text(
                      p.finished(t) ? 'Race complete' : '${p.bonus(t)} coins',
                      style: label(15, ink(context)),
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.emoji_events_rounded,
                    size: 44,
                    color: Color(0xffeea120),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${leagues[p.rank]} league',
                          style: display(23, ink(context)),
                        ),
                        Text(
                          p.rank == 4
                              ? '${p.trophies} trophies'
                              : '${p.trophies} / ${40 * (p.rank + 1)} trophies',
                          style: label(15, ink(context)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 28),
              Text(
                'Win streak  •  ${p.streak}',
                style: display(21, ink(context)),
              ),
              const SizedBox(height: 6),
              Text(
                'Every 3 wins in a row give 15 extra coins and a cutter. Best streak is ${p.bestStreak}.',
                style: label(14, ink(context)),
              ),
            ],
          ),
        ),
        for (final t in Track.values) track(t),
      ],
    );
  }
}
