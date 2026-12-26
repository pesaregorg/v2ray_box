import 'package:material_ui/material_ui.dart';

/// One station of a [RouteLine].
typedef RouteStop = ({IconData icon, String label});

/// The way traffic takes, from this device to the internet. The line is
/// broken while disconnected, solid while connected, and a dot runs along it
/// while the connection is being made.
class RouteLine extends StatefulWidget {
  const RouteLine({
    super.key,
    required this.stops,
    required this.connected,
    required this.connecting,
    required this.color,
    required this.mutedColor,
    required this.background,
  });

  final List<RouteStop> stops;
  final bool connected;
  final bool connecting;
  final Color color;
  final Color mutedColor;

  /// Colour behind the line; the icons cover it with this.
  final Color background;

  @override
  State<RouteLine> createState() => _RouteLineState();
}

class _RouteLineState extends State<RouteLine>
    with SingleTickerProviderStateMixin {
  late final _travel = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  void _update() {
    final still = MediaQuery.disableAnimationsOf(context);
    if (widget.connecting && !still) {
      if (!_travel.isAnimating) _travel.repeat();
    } else {
      _travel.reset();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(RouteLine old) {
    super.didUpdateWidget(old);
    _update();
  }

  @override
  void dispose() {
    _travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.bodySmall!;
    return Semantics(
      label: 'Route: ${widget.stops.map((s) => s.label).join(', ')}',
      excludeSemantics: true,
      child: CustomPaint(
        painter: _LinePainter(
          stops: widget.stops.length,
          solid: widget.connected,
          color: widget.connected ? widget.color : widget.mutedColor,
          dotColor: widget.color,
          travel: _travel,
          rtl: Directionality.of(context) == TextDirection.rtl,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final stop in widget.stops)
              Expanded(
                child: Column(
                  spacing: 6,
                  children: [
                    Container(
                      width: _LinePainter.iconSize,
                      height: _LinePainter.iconSize,
                      decoration: BoxDecoration(
                        color: widget.background,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: widget.connected
                              ? widget.color
                              : widget.mutedColor,
                          width: 1.5,
                        ),
                      ),
                      child: Icon(stop.icon, size: 20, color: widget.color),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 2,
                      ),
                      child: Text(
                        stop.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: labelStyle.copyWith(color: widget.color),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.stops,
    required this.solid,
    required this.color,
    required this.dotColor,
    required this.travel,
    required this.rtl,
  }) : super(repaint: travel);

  static const iconSize = 40.0;

  final int stops;
  final bool solid;
  final Color color;
  final Color dotColor;
  final Animation<double> travel;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    const y = iconSize / 2;
    final start = size.width / stops / 2;
    final end = size.width - start;
    final line = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    if (solid) {
      canvas.drawLine(Offset(start, y), Offset(end, y), line);
    } else {
      for (var x = start; x < end; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(x + 3, y), line);
      }
    }
    if (travel.value > 0) {
      final t = Curves.easeInOut.transform(travel.value);
      final x = start + (end - start) * (rtl ? 1 - t : t);
      canvas.drawCircle(Offset(x, y), 4, Paint()..color = dotColor);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.solid != solid || old.color != color || old.rtl != rtl;
}
