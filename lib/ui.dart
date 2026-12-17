import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'art.dart';
import 'audio.dart';
import 'board.dart';
import 'levels.dart';
import 'save.dart';

bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color ink(BuildContext c) => dark(c) ? snow : navy;
Color paper(BuildContext c) => dark(c) ? const Color(0xff213e66) : snow;
Color soft(BuildContext c) =>
    dark(c) ? const Color(0xff2e4e77) : const Color(0xffe1effb);

BoardStyle finish(Options o) => BoardStyle(
  grid: o.grid,
  accessible: o.accessible,
  skin: o.skin,
  night: o.night,
);

TextStyle display(double size, [Color? color]) => TextStyle(
  fontFamily: 'Lilita',
  fontWeight: FontWeight.normal,
  fontSize: size,
  height: 1.07,
  color: color,
);
TextStyle label([double size = 16, Color? color]) => TextStyle(
  fontFamily: 'Nunito',
  fontSize: size,
  height: 1.22,
  fontWeight: FontWeight.w800,
  color: color,
);
String modeName(Mode m) => switch (m) {
  Mode.campaign => 'Level',
  Mode.timed => 'Time trial',
  Mode.limited => 'Move limit',
  Mode.daily => 'Daily puzzle',
  Mode.endless => 'Endless',
};
String runName(Recipe r) =>
    r.mode == Mode.daily ? 'Daily puzzle' : '${modeName(r.mode)} ${r.number}';

class Lettering extends StatelessWidget {
  const Lettering(
    this.text, {
    super.key,
    this.size = 34,
    this.color = Colors.white,
    this.weight = .083,
  });
  final String text;
  final double size, weight;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final style = display(size);
    Widget outline(Color color, double width) => ExcludeSemantics(
      child: Text(
        text,
        style: style.copyWith(
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = size * width
            ..color = color,
        ),
      ),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: size * .10,
          vertical: size * .13,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.translate(
              offset: Offset(0, size * .058),
              child: outline(const Color(0xff133069), weight * 1.16),
            ),
            outline(const Color(0xff1c448a), weight),
            Text(text, style: style.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

/// Tactile face and fixed lower edge. The hit region does not move on press.
class TileButton extends StatefulWidget {
  const TileButton({
    super.key,
    required this.onTap,
    required this.child,
    this.name,
    this.color,
    this.width,
    this.height = 54,
    this.radius = 19,
    this.depth = 4,
  });
  final VoidCallback? onTap;
  final Widget child;
  final String? name;
  final Color? color;
  final double? width, height;
  final double radius, depth;

  @override
  State<TileButton> createState() => _TileButtonState();
}

class _TileButtonState extends State<TileButton> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? paper(context);
    final enabled = widget.onTap != null;
    void tap() {
      if (widget.name != 'Hint' &&
          widget.name != 'Undo' &&
          widget.name != 'Wait') {
        sound.play(Cue.tap);
      }
      widget.onTap?.call();
    }

    final radius = BorderRadius.circular(widget.radius);
    final base = color == gold
        ? const Color(0xffd17711)
        : Color.lerp(color, const Color(0xff17376c), .35)!;
    final light = Color.lerp(color, Colors.white, color == gold ? .28 : .1)!;
    return Semantics(
      button: true,
      onTap: enabled ? tap : null,
      enabled: enabled,
      label: widget.name,
      excludeSemantics: widget.name != null,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(() => pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => pressed = false) : null,
          onTapCancel: () => setState(() => pressed = false),
          onTap: enabled ? tap : null,
          child: Opacity(
            opacity: enabled ? 1 : .5,
            child: Container(
              width: widget.width,
              height: widget.height,
              decoration: BoxDecoration(
                color: base,
                borderRadius: radius,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x35203766),
                    offset: Offset(0, 4),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 65),
                margin: EdgeInsets.only(
                  top: pressed ? widget.depth : 0,
                  bottom: pressed ? 0 : widget.depth,
                ),
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: Color.lerp(color, Colors.white, .55)!,
                    width: 1.4,
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [light, color],
                  ),
                ),
                child: Center(child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ActionButton extends StatelessWidget {
  const ActionButton(
    this.text,
    this.tap, {
    super.key,
    this.icon,
    this.primary = false,
    this.width,
    this.height = 56,
    this.color,
  });
  final String text;
  final VoidCallback? tap;
  final IconData? icon;
  final bool primary;
  final Color? color;
  final double? width;
  final double height;
  @override
  Widget build(BuildContext context) {
    final tint = primary ? navy : color ?? ink(context);
    return TileButton(
      onTap: tap,
      width: width,
      height: height,
      color: primary ? gold : null,
      name: text,
      depth: primary ? 5 : 3,
      radius: math.min(25, height * .38),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: tint, size: primary ? 30 : 23),
                const SizedBox(width: 6),
              ],
              Text(
                text,
                style: primary ? display(height * .415, tint) : label(17, tint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ToolButton extends StatelessWidget {
  const ToolButton(
    this.icon,
    this.name,
    this.tap, {
    super.key,
    this.tint,
    this.size = 49,
    this.caption = false,
    this.badge,
    this.fill,
  });
  final IconData icon;
  final Color? tint, fill;
  final String name;
  final VoidCallback? tap;
  final double size;
  final bool caption;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final keycap = Stack(
      clipBehavior: Clip.none,
      children: [
        TileButton(
          name: name,
          onTap: tap,
          width: size,
          height: size,
          radius: size * .36,
          color: fill,
          child: Icon(icon, color: tint ?? ink(context), size: size * .58),
        ),
        if (badge != null)
          Positioned(
            top: -5,
            right: -5,
            child: IgnorePointer(
              child: Container(
                alignment: Alignment.center,
                constraints: const BoxConstraints(minHeight: 21, minWidth: 21),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  border: Border.all(width: 1.5, color: Colors.white),
                  color: coral,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(badge!, style: label(12, Colors.white)),
              ),
            ),
          ),
      ],
    );
    if (!caption) return keycap;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        keycap,
        const SizedBox(height: 4),
        ExcludeSemantics(
          child: GestureDetector(
            onTap: tap,
            child: Lettering(name, size: 16, weight: .16),
          ),
        ),
      ],
    );
  }
}

class Coins extends StatelessWidget {
  const Coins(this.value, {super.key});
  final int value;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$value coins',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 15, 4),
      decoration: BoxDecoration(
        color: const Color(0xbb102e67),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x55ffffff), width: 1.4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Coin(),
          const SizedBox(width: 8),
          Text('$value', style: display(21, snow)),
        ],
      ),
    ),
  );
}

class Coin extends StatelessWidget {
  const Coin({super.key, this.size = 30});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xffffe984), width: size * .085),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xffffda5a), Color(0xffffa012)],
      ),
      boxShadow: const [
        BoxShadow(color: Color(0xffc57509), offset: Offset(0, 2)),
      ],
    ),
    child: Icon(
      Icons.star_rounded,
      color: const Color(0xfffff4ac),
      size: size * .72,
    ),
  );
}

class Stars extends StatelessWidget {
  const Stars(this.count, {super.key, this.size = 19});
  final int count;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count of 3 stars',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Icon(
            Icons.star_rounded,
            color: i < count
                ? const Color(0xffffb51f)
                : const Color(0x5589a3c2),
            size: size,
            shadows: i < count
                ? const [Shadow(offset: Offset(0, 1), color: Color(0xffcd731d))]
                : null,
          ),
      ],
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = 18, this.color});
  final Widget child;
  final double padding;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: color ?? paper(context),
      borderRadius: BorderRadius.circular(25),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1d153269),
          blurRadius: 12,
          offset: Offset(0, 5),
        ),
      ],
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

class ScreenHeader extends StatelessWidget {
  const ScreenHeader(this.title, this.back, {super.key, this.trailing});
  final String title;
  final VoidCallback back;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
    child: Row(
      children: [
        ToolButton(Icons.arrow_back_rounded, 'Back', back),
        const SizedBox(width: 8),
        Expanded(child: Lettering(title, size: 34)),
        const SizedBox(width: 8),
        trailing ?? const SizedBox(width: 49),
      ],
    ),
  );
}

class SettingsList extends StatelessWidget {
  const SettingsList(
    this.options,
    this.change, {
    super.key,
    this.guide,
    this.tutorial,
  });
  final Options options;
  final VoidCallback change;
  final VoidCallback? guide, tutorial;
  @override
  Widget build(BuildContext context) {
    final o = options;
    Widget toggle(
      String name,
      IconData icon,
      bool on,
      ValueChanged<bool> edit,
    ) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      activeThumbColor: mint,
      activeTrackColor: const Color(0xff9ae7d5),
      title: Text(name, style: label(16, ink(context))),
      secondary: Icon(icon, color: ink(context)),
      value: on,
      onChanged: (v) {
        edit(v);
        change();
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (guide != null) ...[
          ActionButton('How to play', guide, icon: Icons.help_rounded),
          const SizedBox(height: 12),
        ],
        toggle(
          'Dark theme',
          Icons.dark_mode_rounded,
          o.night,
          (v) => o.night = v,
        ),
        toggle('Grid lines', Icons.grid_4x4_rounded, o.grid, (v) => o.grid = v),
        toggle(
          'Color-blind palette',
          Icons.visibility_rounded,
          o.accessible,
          (v) => o.accessible = v,
        ),
        toggle(
          'Reduce motion',
          Icons.animation_rounded,
          !o.motion,
          (v) => o.motion = !v,
        ),
        toggle(
          'Sound effects',
          Icons.volume_up_rounded,
          o.sound,
          (v) => o.sound = v,
        ),
        toggle('Music', Icons.music_note_rounded, o.music, (v) => o.music = v),
        toggle(
          'Haptics',
          Icons.vibration_rounded,
          o.haptics,
          (v) => o.haptics = v,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text('Camera sensitivity', style: label(16, ink(context))),
            ),
            Text(
              '${(o.sensitivity * 100).round()}%',
              style: label(15, ink(context)),
            ),
          ],
        ),
        Slider(
          min: .5,
          max: 1.8,
          divisions: 13,
          value: o.sensitivity,
          onChanged: (v) {
            o.sensitivity = v;
            change();
          },
          activeColor: skyBlue,
        ),
        if (tutorial != null)
          ActionButton(
            'Play the tutorial',
            tutorial,
            icon: Icons.school_rounded,
            primary: true,
          ),
      ],
    );
  }
}
