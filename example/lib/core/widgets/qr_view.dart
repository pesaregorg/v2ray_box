import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../theme/app_theme.dart';

/// [data] as a QR code, dark on white in both themes so that cameras read it.
class QrView extends StatelessWidget {
  const QrView(this.data, {super.key, required this.label});

  final String data;

  /// For screen readers.
  final String label;

  @override
  Widget build(BuildContext context) {
    final QrImage image;
    try {
      image = QrImage(
        QrCode(
          payload: QrPayload.fromString(data),
          errorCorrectLevel: QrErrorCorrectLevel.low,
        ),
      );
    } on Exception {
      return const Padding(
        padding: EdgeInsetsDirectional.symmetric(vertical: 24),
        child: Text('This link is too long for a QR code. Copy it instead.'),
      );
    }
    return Semantics(
      label: label,
      image: true,
      child: AspectRatio(
        aspectRatio: 1,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: Color(0xFFFFFFFF),
            borderRadius: Corners.field,
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.all(16),
            child: CustomPaint(painter: _QrPainter(image)),
          ),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.shortestSide / image.moduleCount;
    final path = Path();
    for (var row = 0; row < image.moduleCount; row++) {
      for (var column = 0; column < image.moduleCount; column++) {
        if (image.isDark(row, column)) {
          // A little overlap hides the seams between cells.
          path.addRect(
            Rect.fromLTWH(column * cell, row * cell, cell + 0.3, cell + 0.3),
          );
        }
      }
    }
    canvas.drawPath(path, Paint()..color = const Color(0xFF12171D));
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}
