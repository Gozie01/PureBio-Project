import 'package:flutter/material.dart';

import '../models/vital_model.dart';

class TrendChart extends StatelessWidget {
  const TrendChart({
    required this.samples,
    required this.color,
    this.height = 58,
    super.key,
  });

  final List<VitalSample> samples;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _TrendChartPainter(
          samples: samples,
          color: color,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  _TrendChartPainter({
    required this.samples,
    required this.color,
  });

  final List<VitalSample> samples;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2) {
      return;
    }

    final values = samples
        .map((sample) => sample.primaryValue ?? sample.secondaryValue)
        .whereType<double>()
        .toList();

    if (values.length < 2) {
      return;
    }

    final minValue = values.reduce((left, right) => left < right ? left : right);
    final maxValue = values.reduce((left, right) => left > right ? left : right);
    final range = (maxValue - minValue).abs() < 0.1 ? 1.0 : maxValue - minValue;

    final path = Path();
    for (var index = 0; index < values.length; index++) {
      final dx = index / (values.length - 1) * size.width;
      final normalized = (values[index] - minValue) / range;
      final dy = size.height - (normalized * (size.height - 8)) - 4;

      if (index == 0) {
        path.moveTo(dx, dy);
      } else {
        path.lineTo(dx, dy);
      }
    }

    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: <Color>[
          color.withValues(alpha: 0.22),
          color.withValues(alpha: 0.02),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) {
    return oldDelegate.samples != samples || oldDelegate.color != color;
  }
}
