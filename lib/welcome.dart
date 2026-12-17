import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'art.dart';
import 'board.dart';
import 'game.dart';
import 'ui.dart';

const _clear = Color(0xff00855b), _blocked = Color(0xffd22c47);

/// First launch offers direct play. A visit from Settings is read-only.
class Welcome extends StatelessWidget {
  const Welcome({
    super.key,
    required this.example,
    required this.style,
    required this.leave,
    required this.practice,
    required this.play,
  });
  final Position example;
  final BoardStyle style;
  final VoidCallback leave, practice;
  final VoidCallback? play;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide =
          bounds.maxWidth > bounds.maxHeight * 1.15 && bounds.maxWidth >= 450;
      final compact = bounds.maxHeight < (wide ? 390 : 670);
      final gutter = compact ? 12.0 : 18.0;
      final gap = SizedBox(height: compact ? 8 : 15);
      final icons = bounds.maxWidth > (wide ? 780 : 364);
      final rules = _rules(context, compact);
      final illustration = Column(
        children: [
          Row(
            children: [
              if (play == null)
                ToolButton(Icons.arrow_back_rounded, 'Back', leave)
              else
                ToolButton(Icons.home_rounded, 'Home', leave),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: const Lettering('How to play', size: 42),
                ),
              ),
              SizedBox(width: wide && compact ? 0 : 57),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xb3102e67),
              borderRadius: BorderRadius.circular(22),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
            child: Text(
              'Clear all six faces.',
              textAlign: TextAlign.center,
              style: label(compact ? 15 : 17, snow),
            ),
          ),
          Expanded(
            child: Semantics(
              image: true,
              label:
                  'On the front face, the upper arrow can escape to the right. '
                  'It blocks the arrow below it.',
              child: CustomPaint(
                size: Size.infinite,
                painter: _Example(example, style),
              ),
            ),
          ),
        ],
      );
      // On small screens, scroll only the rules. Keep the diagram and the
      // actions visible while the player reads the instructions.
      final controls = Column(
        mainAxisSize: wide ? MainAxisSize.min : MainAxisSize.max,
        children: [
          if (wide)
            Flexible(child: rules)
          else
            Expanded(
              child: LayoutBuilder(
                builder: (context, area) => Column(
                  children: [
                    Expanded(child: illustration),
                    gap,
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: area.maxHeight * .52,
                      ),
                      child: rules,
                    ),
                  ],
                ),
              ),
            ),
          gap,
          Row(
            children: [
              Expanded(
                flex: 2,
                child: ActionButton(
                  'Practice',
                  practice,
                  icon: icons ? Icons.school_rounded : null,
                  primary: play == null,
                  height: compact ? 51 : 62,
                ),
              ),
              if (play != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: ActionButton(
                    'Play level 1',
                    play,
                    icon: icons ? Icons.play_arrow_rounded : null,
                    primary: true,
                    height: compact ? 51 : 62,
                  ),
                ),
              ],
            ],
          ),
        ],
      );
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 10),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: wide ? 1020 : 490,
              maxHeight: wide ? 540 : 936,
            ),
            child: wide
                ? Row(
                    children: [
                      Expanded(flex: 9, child: illustration),
                      SizedBox(width: gutter),
                      Expanded(flex: 10, child: controls),
                    ],
                  )
                : controls,
          ),
        ),
      );
    },
  );

  Widget _rules(BuildContext context, bool compact) {
    final accent = dark(context) ? gold : skyBlue;
    Widget row(IconData icon, Color color, String text) => Row(
      children: [
        Icon(icon, size: compact ? 23 : 27, color: color),
        SizedBox(width: compact ? 8 : 11),
        Expanded(
          child: Text(text, style: label(compact ? 14 : 16, ink(context))),
        ),
      ],
    );
    final gap = SizedBox(height: compact ? 6 : 12);
    return Panel(
      padding: compact ? 13 : 18,
      child: Scrollbar(
        thumbVisibility: true,
        child: SingleChildScrollView(
          primary: true,
          padding: const EdgeInsets.only(right: 5),
          child: Column(
            children: [
              row(
                Icons.check_circle_rounded,
                dark(context) ? const Color(0xff65f3c6) : _clear,
                'Tap an arrow with a clear path to the edge.',
              ),
              gap,
              row(
                Icons.cancel_rounded,
                dark(context) ? const Color(0xffff94a9) : _blocked,
                'Launching a blocked arrow costs one heart.',
              ),
              Divider(height: compact ? 14 : 22, color: soft(context)),
              row(
                Icons.touch_app_rounded,
                accent,
                'Hold to preview. Lift to launch or slide away to cancel.',
              ),
              gap,
              row(
                Icons.threed_rotation_rounded,
                accent,
                'Drag to rotate. Pinch to zoom.',
              ),
              gap,
              row(
                Icons.center_focus_strong_rounded,
                accent,
                'Tap Reset view to center the cube.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Use the actual practice arrows and their paths. Mark their two outcomes
/// together so the example is readable without animation or color.
class _Example extends CubePainter {
  _Example(Position example, BoardStyle style)
    : super(
        example,
        const Orbit(yaw: -.42, pitch: .36, zoom: 1.04),
        style: style,
      );

  @override
  void paint(Canvas canvas, Size size) {
    super.paint(canvas, size);
    final projection = Projection(state.puzzle.shape, size, orbit);
    for (final id in [0, 1]) {
      final trace = state.trace(state.pieces[id]!);
      final (cell, dir) = trace.route.last;
      final direction = projection.vector(cell.side.towards(dir));
      final start = projection.at(trace.route.first.$1) + direction * .32;
      final end =
          projection.at(cell) + direction * (trace.blocked ? -.37 : .58);
      final tint = trace.blocked ? _blocked : _clear;
      final pen = Paint()..strokeCap = StrokeCap.round;
      if (!trace.blocked) {
        canvas.drawLine(
          start,
          end,
          pen
            ..strokeWidth = 6
            ..color = snow,
        );
        canvas.drawLine(
          start,
          end,
          pen
            ..strokeWidth = 3
            ..color = tint,
        );
      }
      final radius = math.min(projection.scale * .21, 15.0);
      canvas.drawCircle(end, radius + 2, pen..color = snow);
      canvas.drawCircle(end, radius, pen..color = tint);
      pen
        ..strokeWidth = radius * .25
        ..color = snow
        ..style = PaintingStyle.stroke;
      if (trace.blocked) {
        for (final x in [-.38, .38]) {
          final delta = Offset(x, .38) * radius;
          canvas.drawLine(end - delta, end + delta, pen);
        }
      } else {
        canvas.drawPath(
          Path()
            ..moveTo(end.dx - radius * .49, end.dy)
            ..relativeLineTo(radius * .34, radius * .34)
            ..relativeLineTo(radius * .63, -radius * .73),
          pen,
        );
      }
    }
  }
}
