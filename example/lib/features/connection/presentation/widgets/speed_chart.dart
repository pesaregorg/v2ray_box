import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../../core/format.dart';
import '../../domain/connection_info.dart';

/// Download (filled) and upload (line) over the last minute, both on the scale
/// of the highest value. The newest sample is at the end of the line.
class SpeedChart extends StatelessWidget {
  const SpeedChart({super.key, required this.history, required this.color});

  final SpeedHistory history;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final peak = history.samples.fold(
      0,
      (m, s) => max(m, max(s.downlink, s.uplink)),
    );
    return Semantics(
      label: 'Speed over the last minute, at most ${formatBytes(peak)}/s',
      child: SizedBox(
        height: 64,
        width: double.infinity,
        child: CustomPaint(
          painter: _ChartPainter(
            down: [for (final s in history.samples) s.downlink],
            up: [for (final s in history.samples) s.uplink],
            peak: max(peak, 1024),
            color: color,
            rtl: Directionality.of(context) == TextDirection.rtl,
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.down,
    required this.up,
    required this.peak,
    required this.color,
    required this.rtl,
  });

  final List<int> down;
  final List<int> up;
  final int peak;
  final Color color;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()..color = color.withValues(alpha: 0.35),
    );
    if (down.length < 2) return;
    final step = size.width / (SpeedHistory.length - 1);
    Path line(List<int> values) {
      final path = Path();
      final offset = SpeedHistory.length - values.length;
      for (final (i, value) in values.indexed) {
        final x = (offset + i) * step;
        final y = size.height - value / peak * (size.height - 2);
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      return path;
    }

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    final downLine = line(down);
    canvas.drawPath(
      Path.from(downLine)
        ..lineTo(size.width, size.height)
        ..lineTo((SpeedHistory.length - down.length) * step, size.height)
        ..close(),
      Paint()..color = color.withValues(alpha: 0.22),
    );
    canvas.drawPath(downLine, stroke);
    canvas.drawPath(
      line(up),
      stroke
        ..strokeWidth = 1.5
        ..color = color.withValues(alpha: 0.6),
    );
  }

  @override
  bool shouldRepaint(_ChartPainter old) => true;
}
