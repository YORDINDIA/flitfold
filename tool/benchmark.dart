// Run on a device with flutter run --profile -t tool/benchmark.dart.
// This separate entry point never opens, reads or writes a player's profile.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flitfold/art.dart';
import 'package:flitfold/board.dart';
import 'package:flitfold/levels.dart';
import 'package:flutter/material.dart';

void main() => runApp(
  const MaterialApp(debugShowCheckedModeBanner: false, home: RotationCheck()),
);

class RotationCheck extends StatefulWidget {
  const RotationCheck({super.key});
  @override
  State<RotationCheck> createState() => _RotationCheckState();
}

class _RotationCheckState extends State<RotationCheck>
    with SingleTickerProviderStateMixin {
  final frames = <FrameTiming>[];
  final cache = FaceCache();
  late final spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  );
  late final state = const Recipe(Mode.campaign, 200).build().start();
  Timer? delay;
  String result = 'Rotating level 200 for 10 seconds';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addTimingsCallback(_collect);
    spin.forward().whenComplete(() {
      // The engine can send several frames together in a release build.
      delay = Timer(const Duration(milliseconds: 1400), _report);
    });
  }

  void _collect(List<FrameTiming> batch) => frames.addAll(batch);
  int _time(FrameTiming frame) =>
      frame.timestampInMicroseconds(FramePhase.vsyncStart);

  void _report() {
    if (!mounted || frames.isEmpty) return;
    final start = _time(frames.first);
    // Discard one second of warm-up and the final half second.
    final sample = frames.where((f) {
      final us = _time(f) - start;
      return us >= 1000000 && us < 9500000;
    }).toList();
    if (sample.length < 2) {
      setState(() => result = 'Too few frames. Run in the foreground.');
      return;
    }
    final span = _time(sample.last) - _time(sample.first);
    final fps = (sample.length - 1) * 1000000 / span;
    String p95(Duration Function(FrameTiming) metric) {
      final us = sample.map((f) => metric(f).inMicroseconds).toList()..sort();
      return (us[(us.length * .95).ceil() - 1] / 1000).toStringAsFixed(2);
    }

    final slow = sample
        .where(
          (f) =>
              math.max(
                f.buildDuration.inMicroseconds,
                f.rasterDuration.inMicroseconds,
              ) >
              16667,
        )
        .length;
    setState(() {
      result =
          '${state.pieces.length} arrows, ${sample.length} frames, ${fps.toStringAsFixed(1)} FPS\n'
          'Build p95 ${p95((f) => f.buildDuration)} ms\n'
          'Raster p95 ${p95((f) => f.rasterDuration)} ms\n'
          '$slow frames over 16.67 ms in either phase';
    });
    debugPrint('Flitfold benchmark ${result.replaceAll('\n', ' | ')}');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeTimingsCallback(_collect);
    delay?.cancel();
    spin.dispose();
    cache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: Valley(night: false, scene: 0, quiet: true),
          ),
        ),
        SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 54),
              Text(
                result,
                style: const TextStyle(fontSize: 17, color: Colors.white),
                textAlign: TextAlign.center,
              ),
              Expanded(
                child: AnimatedBuilder(
                  animation: spin,
                  builder: (context, _) {
                    final a = spin.value * math.pi * 4;
                    return CustomPaint(
                      size: Size.infinite,
                      painter: CubePainter(
                        state,
                        Orbit(yaw: a, pitch: math.sin(a) * 1.32),
                        cache: cache,
                        style: const BoardStyle(
                          skin: int.fromEnvironment('SKIN'),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 104),
            ],
          ),
        ),
      ],
    ),
  );
}
