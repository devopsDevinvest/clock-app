import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A minimal clock face showing the current time.
class ClockDial extends StatefulWidget {
  final double size;
  final Color color;
  final Color handColor;

  const ClockDial({
    super.key,
    required this.size,
    required this.color,
    required this.handColor,
  });

  @override
  State<ClockDial> createState() => _ClockDialState();
}

class _ClockDialState extends State<ClockDial> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _DialPainter(DateTime.now(), widget.color, widget.handColor),
        ),
      );
}

class _DialPainter extends CustomPainter {
  final DateTime time;
  final Color color;
  final Color handColor;

  _DialPainter(this.time, this.color, this.handColor);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;

    // turn is a fraction of a full lap, clockwise from twelve
    Offset at(double turn, double distance) {
      final angle = turn * 2 * math.pi - math.pi / 2;
      return center + Offset(math.cos(angle), math.sin(angle)) * radius * distance;
    }

    void line(double turn, double from, double to, double width, Color lineColor) =>
        canvas.drawLine(
          at(turn, from),
          at(turn, to),
          Paint()
            ..color = lineColor
            ..strokeWidth = math.max(1, radius * width)
            ..strokeCap = StrokeCap.round,
        );

    for (var i = 0; i < 60; i++) {
      final isHour = i % 5 == 0;
      if (!isHour && size.width < 120) continue;
      line(i / 60, isHour ? 0.86 : 0.94, 0.98, isHour ? 0.018 : 0.006,
          isHour ? color : color.withValues(alpha: 0.5));
    }
    line((time.hour % 12 + time.minute / 60) / 12, 0, 0.48, 0.045, handColor);
    line((time.minute + time.second / 60) / 60, 0, 0.74, 0.028, handColor);
    canvas.drawCircle(center, radius * 0.05, Paint()..color = handColor);
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.time != time || old.color != color || old.handColor != handColor;
}
