import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

const navy = Color(0xff173564);
const gold = Color(0xffffcd40);
const skyBlue = Color(0xff3576df);
const mint = Color(0xff008f83);
const coral = Color(0xffe94955);
const snow = Color(0xfffafeff);
const deep = Color(0xff13294b);

/// Static vector scenery. Separate the sky from the board repaint boundary.
class Valley extends CustomPainter {
  const Valley({this.night = false, this.scene = 0, this.quiet = false});
  final bool night, quiet;
  final int scene;

  static const _sky = [
    [
      Color(0xff2864cc),
      Color(0xff55a9f7),
      Color(0xffa9e6ff),
      Color(0xffffefce),
    ],
    [
      Color(0xff5b51b1),
      Color(0xffb07cce),
      Color(0xffffab95),
      Color(0xffffedb8),
    ],
    [
      Color(0xff126394),
      Color(0xff24b6be),
      Color(0xffa9f5db),
      Color(0xfffdefc1),
    ],
    [
      Color(0xff474c9e),
      Color(0xff7797eb),
      Color(0xffdcc8f7),
      Color(0xffffdbeb),
    ],
  ];
  static const _dusk = [
    [
      Color(0xff091837),
      Color(0xff183971),
      Color(0xff3671aa),
      Color(0xff80d1d8),
    ],
    [
      Color(0xff211836),
      Color(0xff522753),
      Color(0xff9d507d),
      Color(0xffffb17f),
    ],
    [
      Color(0xff081d30),
      Color(0xff084957),
      Color(0xff078275),
      Color(0xff89d9ae),
    ],
    [
      Color(0xff160f3b),
      Color(0xff392d74),
      Color(0xff877acc),
      Color(0xffcfbcfb),
    ],
  ];

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    final k = math.min(w, h) / 400;
    final palette = night ? _dusk[scene] : _sky[scene];
    final paint = Paint();
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    Color haze(Color a) =>
        quiet ? mix(a, night ? deep : snow, night ? .45 : .34) : a;
    final rng = math.Random(700 + scene);
    final horizon = h * (quiet ? .87 : .80);
    c.drawRect(
      Offset.zero & size,
      paint
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, horizon),
          palette.map(haze).toList(),
          const [0, .36, .78, 1],
        ),
    );
    final sun = Offset(w * .81, horizon - 108 * k);
    final glow = night ? const Color(0x90b6fcff) : const Color(0xfffff6d1);
    c.drawCircle(
      sun,
      154 * k,
      paint
        ..shader = ui.Gradient.radial(
          sun,
          154 * k,
          [glow, glow.withValues(alpha: .25), glow.withValues(alpha: 0)],
          const [0, .28, 1],
        ),
    );
    paint.shader = null;
    if (!quiet || night) {
      for (var i = 0; i < (night ? 114 : 27); i++) {
        final p = Offset(
          rng.nextDouble() * w,
          rng.nextDouble() * horizon * .76,
        );
        final r = (.45 + rng.nextDouble() * 1.2) * k;
        paint.color = snow.withValues(
          alpha: (.25 + rng.nextDouble() * .6) * (night ? 1 : .64),
        );
        if (i % 9 == 0) {
          sparkle(c, p, r * 4, paint.color);
        } else {
          c.drawCircle(p, r, paint);
        }
      }
    }
    c.drawCircle(
      sun,
      (night ? 20 : 31) * k,
      paint..color = night ? const Color(0xffeffffa) : const Color(0xfffffcdf),
    );
    if (night) {
      for (final (dx, dy, r) in [
        (-6.0, 2.0, 4.0),
        (5.0, 9.0, 2.8),
        (-1.0, -10.0, 2.4),
      ]) {
        c.drawCircle(
          sun + Offset(dx, dy) * k,
          r * k,
          paint..color = const Color(0x4497cdec),
        );
      }
    }
    void cloud(double x, double y, double scale) {
      c.save();
      c.translate(x * w, y * horizon);
      c.scale(k * scale);
      final puff = Path()
        ..moveTo(-94, 5)
        ..quadraticBezierTo(-94, -3, -69, -4)
        ..cubicTo(-67, -17, -56, -23, -38, -21)
        ..cubicTo(-28, -61, 29, -61, 38, -16)
        ..quadraticBezierTo(60, -24, 69, -6)
        ..quadraticBezierTo(90, -5, 94, 4)
        ..quadraticBezierTo(5, 10, -94, 5);
      final tint = night ? palette[2] : Colors.white;
      c.drawPath(
        puff,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -48),
            const Offset(0, 8),
            [
              tint.withValues(alpha: night ? .35 : .9),
              tint.withValues(alpha: night ? .09 : .35),
            ],
          ),
      );
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-35, 13, 98, 3),
          const Radius.circular(3),
        ),
        Paint()..color = tint.withValues(alpha: .29),
      );
      c.restore();
    }

    cloud(-.06, .38, 1.0);
    cloud(1.05, .31, .72);
    cloud(.96, .49, .48);
    cloud(.08, .69, .56);
    cloud(1.03, .79, 1.14);
    cloud(.31, .81, .36);
    if (!quiet) {
      for (final (x, y, r) in [
        (.16, .69, 6.0),
        (.21, .66, 4.0),
        (.235, .70, 3.0),
      ]) {
        final p = Offset(w * x, horizon * y);
        final d = k * r;
        c.drawPath(
          Path()
            ..moveTo(p.dx - d, p.dy - d * .4)
            ..relativeQuadraticBezierTo(d * .68, 0, d, d * .4)
            ..relativeQuadraticBezierTo(d * .30, -d * .6, d, -d * .64),
          Paint()
            ..color = palette[0].withValues(alpha: .56)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.6 * k,
        );
      }
    }

    // Distinct, asymmetric peaks on either side of a glacial lake.
    void peak(
      double base,
      double width,
      double rise,
      Color light,
      Color shade,
    ) {
      final x = w * base, r = w * width, y = horizon - rise * k, dy = rise * k;
      Offset v(double a, double b) => Offset(x + r * a, y + dy * b);
      void facet(List<Offset> pts, Color color) =>
          c.drawPath(Path()..addPolygon(pts, true), paint..color = color);
      final a = v(0, 0), b = v(-1, 1.02), d = v(1, 1.02);
      final ridge = [
        a,
        v(-.08, .18),
        v(.01, .29),
        v(-.13, .48),
        v(-.08, .6),
        v(-.26, .81),
        v(-.19, 1.02),
      ];
      facet([
        a,
        v(-.19, .18),
        v(-.28, .22),
        v(-.51, .56),
        v(-.57, .57),
        b,
        d,
        v(.56, .57),
        v(.38, .47),
        v(.25, .25),
        v(.19, .24),
      ], light);
      facet([
        ...ridge,
        d,
        v(.56, .57),
        v(.38, .47),
        v(.25, .25),
        v(.19, .24),
      ], shade);
      facet([
        v(-.57, .57),
        v(-.44, .63),
        v(-.19, .41),
        v(-.34, .68),
        b,
      ], mix(light, shade, .27));
      facet([
        v(.38, .47),
        v(.43, .62),
        v(.69, .85),
        v(.29, .62),
        v(.13, .46),
      ], mix(light, shade, .65));
      final ice = night ? mix(light, Colors.white, .36) : mix(light, snow, .82);
      facet([
        a,
        v(-.19, .18),
        v(-.28, .22),
        v(-.41, .42),
        v(-.24, .31),
        v(-.25, .39),
        v(-.09, .22),
        v(-.08, .34),
        v(.04, .19),
        v(.16, .29),
      ], ice);
      facet([
        a,
        v(.19, .24),
        v(.25, .25),
        v(.34, .40),
        v(.15, .28),
        v(.17, .37),
        v(.01, .29),
        v(-.08, .18),
      ], mix(ice, shade, .52));
    }

    final mountain = mix(palette[0], palette[2], .46);
    final far = haze(mix(mountain, palette[2], .58));
    final mid = haze(mix(mountain, palette[0], .22));
    final base = haze(mix(palette.first, deep, night ? .70 : .27));
    peak(.44, .4, 76, far, haze(mountain));
    peak(.67, .42, 102, far, haze(mountain));
    peak(.25, .40, 124, far, mid);
    peak(.95, .46, 155, haze(mountain), base);
    peak(.012, .51, 171, haze(mountain), base);
    final water = mix(palette[1], palette[2], .62);
    c.drawRect(
      Rect.fromLTRB(0, horizon, w, h),
      paint
        ..shader = ui.Gradient.linear(
          Offset(0, horizon),
          Offset(0, h),
          [haze(palette[2]), water, base],
          const [0, .25, 1],
        ),
    );
    paint.shader = null;
    for (var i = 0; i < 58; i++) {
      final x = rng.nextDouble() * w,
          y = horizon + rng.nextDouble() * (h - horizon);
      final len = (3 + rng.nextDouble() * 32) * k;
      c.drawLine(
        Offset(x, y),
        Offset(x + len, y),
        paint
          ..strokeWidth = rng.nextDouble() * 2 * k
          ..color = snow.withValues(alpha: .13 + rng.nextDouble() * .32),
      );
    }
    for (var side = 0; side < 2; side++) {
      c.save();
      if (side == 1) {
        c.translate(w, 0);
        c.scale(-1, 1);
      }
      for (var layer = 0; layer < 3; layer++) {
        final color = mix(base, deep, .23 + .31 * layer);
        final edge = w * (.36 - layer * .045 + side * .06);
        final bottom = horizon + (1 + layer * 34) * k;
        final path = Path()
          ..moveTo(0, bottom - 67 * k)
          ..quadraticBezierTo(edge * .8, bottom - 4 * k, edge, bottom)
          ..lineTo(0, bottom + 2 * k)
          ..close();
        c.drawPath(path, paint..color = color);
        for (var i = 0; i < 55; i++) {
          final f = rng.nextDouble();
          final x = edge * f;
          final y = bottom - 53 * k * math.pow(1 - f, 1.48);
          final s =
              (.5 + .5 * rng.nextDouble()) * k * (1 - f * .8) * (layer + 1);
          final tree = Path()
            ..moveTo(x - 7 * s, y)
            ..lineTo(x - 3 * s, y - 7 * s)
            ..lineTo(x - 5 * s, y - 7 * s)
            ..lineTo(x - 2 * s, y - 13 * s)
            ..lineTo(x - 3.7 * s, y - 13 * s)
            ..lineTo(x, y - 25 * s)
            ..lineTo(x + 4 * s, y - 13 * s)
            ..lineTo(x + 2 * s, y - 13 * s)
            ..lineTo(x + 5 * s, y - 7 * s)
            ..lineTo(x + 3 * s, y - 7 * s)
            ..lineTo(x + 7 * s, y)
            ..close();
          c.drawPath(tree, paint);
        }
      }
      c.restore();
    }
    c.drawRect(
      Rect.fromLTWH(0, h * .84, w, h * .16),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, h * .84), Offset(0, h), [
          deep.withValues(alpha: 0),
          deep.withValues(alpha: .44),
        ]),
    );
  }

  @override
  bool shouldRepaint(Valley old) =>
      old.night != night || old.scene != scene || old.quiet != quiet;
}

void sparkle(Canvas c, Offset p, double r, Color color) {
  final path = Path()
    ..moveTo(0, -r)
    ..quadraticBezierTo(.1 * r, -.1 * r, .78 * r, 0)
    ..quadraticBezierTo(.1 * r, .1 * r, 0, r)
    ..quadraticBezierTo(-.1 * r, .1 * r, -.78 * r, 0)
    ..quadraticBezierTo(-.1 * r, -.1 * r, 0, -r);
  c.drawPath(path.shift(p), Paint()..color = color);
}
