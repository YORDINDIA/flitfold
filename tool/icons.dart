// Generate platform art directly from our 3D projection.
// Run with flutter test tool/icons.dart from the project root.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flitfold/art.dart';
import 'package:flitfold/board.dart';
import 'package:flitfold/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void icon(Canvas c, {required bool full, required bool adaptive}) {
  const bounds = Rect.fromLTWH(0, 0, 108, 108);
  if (full) {
    c.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(14, 0),
          const Offset(95, 108),
          const [Color(0xff5de4ff), Color(0xff2584eb), Color(0xff303fc1)],
          const [0, .48, 1],
        ),
    );
    for (final (x, y, r) in [
      (18.0, 19.0, 6.5),
      (92.0, 77.0, 7.0),
      (84.0, 15.0, 3.0),
      (14.0, 86.0, 3.4),
    ]) {
      sparkle(c, Offset(x, y), r, Colors.white);
    }
  }
  c.save();
  final factor = adaptive ? .625 : .928;
  c.translate(54 * (1 - factor), 54 * (1 - factor));
  c.scale(factor);
  final view = Projection(
    const Shape.cube(3),
    bounds.size,
    const Orbit(yaw: .67, pitch: .57),
  );
  const colors = [Color(0xfff9fdff), Color(0xffc6e3ff), Color(0xfff6fcff)];
  const faces = [Face.front, Face.right, Face.top];
  const inks = [Color(0xfff2473c), Color(0xff2455da), Color(0xff00998c)];
  for (final (i, f) in faces.indexed) {
    final plane = view.faces[f]!;
    c.save();
    plane.apply(c);
    final tile = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 3, 3),
      const Radius.circular(.13),
    );
    c.drawRRect(tile, Paint()..color = const Color(0xff849fd0));
    c.drawRRect(
      tile.deflate(.032),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(.2, 0), const Offset(3, 3), [
          colors[i],
          Color.lerp(colors[i], const Color(0xff648ad5), i == 2 ? 0 : .18)!,
        ]),
    );
    c.drawRRect(
      tile.deflate(.057),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .05
        ..color = const Color(0xe9ffffff),
    );
    c.translate(1.5, 1.5);
    c.rotate(const [0, -1.0, 1.0][i] * math.pi / 2);
    c.translate(-1.5, -1.5);
    final line = Path()
      ..moveTo(.55, 2.35)
      ..lineTo(.55, 1.37)
      ..quadraticBezierTo(.55, 1, .95, 1)
      ..lineTo(1.92, 1);
    final head = Path()
      ..addPolygon(const [
        Offset(1.74, .41),
        Offset(2.65, 1),
        Offset(1.74, 1.59),
      ], true);
    void arrow(Color shade) {
      final p = Paint()
        ..color = shade
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      c.drawPath(
        line,
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = .42,
      );
      c.drawPath(head, p..strokeWidth = .16);
      c.drawPath(head, p..style = PaintingStyle.fill);
    }

    c.save();
    c.translate(.02, .095);
    arrow(const Color(0x55213a77));
    c.restore();
    arrow(inks[i]);
    c.restore();
  }
  c.restore();
}

// Encode solid icons as truecolor RGB. The App Store rejects alpha channels
// even when every pixel is opaque. Preserve alpha on splash layers.
Uint8List opaquePng(ByteData pixels, int n) {
  final png = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
  Uint8List word(int value) =>
      (ByteData(4)..setUint32(0, value)).buffer.asUint8List();
  void chunk(String tag, List<int> payload) {
    var crc = 0xffffffff;
    for (final bytes in [tag.codeUnits, payload]) {
      for (final byte in bytes) {
        crc ^= byte;
        for (var bit = 0; bit < 8; bit++) {
          crc = (crc >> 1) ^ (crc.isOdd ? 0xedb88320 : 0);
        }
      }
    }
    png
      ..add(word(payload.length))
      ..add(tag.codeUnits)
      ..add(payload)
      ..add(word(crc ^ 0xffffffff));
  }

  final rows = Uint8List(n * (3 * n + 1));
  for (int row = 0; row < n; row++) {
    var to = row * (3 * n + 1) + 1;
    for (int col = 0; col < n; col++) {
      final from = 4 * (row * n + col);
      assert(pixels.getUint8(from + 3) == 255);
      for (var i = 0; i < 3; i++) {
        rows[to++] = pixels.getUint8(from + i);
      }
    }
  }
  chunk('IHDR', [...word(n), ...word(n), 8, 2, 0, 0, 0]);
  chunk('IDAT', zlib.encode(rows));
  chunk('IEND', []);
  return png.takeBytes();
}

Future<void> render(
  String path,
  int dimension, {
  bool full = true,
  bool adaptive = false,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(dimension / 108);
  icon(canvas, full: full, adaptive: adaptive);
  final picture = recorder.endRecording();
  final rendered = await picture.toImage(dimension, dimension);
  final data = (await rendered.toByteData(
    format: full ? ui.ImageByteFormat.rawRgba : ui.ImageByteFormat.png,
  ))!;
  final output = File(path)..parent.createSync(recursive: true);
  output.writeAsBytesSync(
    full ? opaquePng(data, dimension) : data.buffer.asUint8List(),
  );
  rendered.dispose();
  picture.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Render launcher and splash artwork', () async {
    const ios = 'ios/Runner/Assets.xcassets';
    const android = 'android/app/src/main/res';
    const set = '$ios/AppIcon.appiconset';
    final specs = jsonDecode(File('$set/Contents.json').readAsStringSync());
    for (final image in specs['images']) {
      final size = double.parse(image['size'].split('x').first);
      final scale = int.parse(image['scale'][0]);
      await render('$set/${image["filename"]}', (size * scale).round());
    }
    for (var s = 1; s <= 3; s++) {
      final suffix = s == 1 ? '' : '@${s}x';
      await render(
        '$ios/LaunchImage.imageset/LaunchImage$suffix.png',
        124 * s,
        full: false,
      );
    }
    for (final (density, scale) in [
      ('mdpi', 1.0),
      ('hdpi', 1.5),
      ('xhdpi', 2.0),
      ('xxhdpi', 3.0),
      ('xxxhdpi', 4.0),
    ]) {
      await render(
        '$android/mipmap-$density/ic_launcher.png',
        (48 * scale).round(),
      );
      await render(
        '$android/drawable-$density/ic_foreground.png',
        (108 * scale).round(),
        full: false,
        adaptive: true,
      );
      await render(
        '$android/drawable-$density/launch_image.png',
        (124 * scale).round(),
        full: false,
      );
    }
  });
}
