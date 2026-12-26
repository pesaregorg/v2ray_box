import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/widgets/layout.dart';

/// Whether the camera can be used. This is about `mobile_scanner`, which has no
/// Windows and Linux version, so `CoreInfo.capabilities` cannot answer it.
///
/// It runs on macOS too, but macOS ends an app that opens the camera without an
/// `NSCameraUsageDescription` in `macos/Runner/Info.plist`. Add that first.
bool get canScanQr => switch (defaultTargetPlatform) {
  TargetPlatform.android || TargetPlatform.iOS => true,
  _ => false,
};

/// Reads one QR code and returns its text.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  var _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    final text = capture.barcodes.firstOrNull?.rawValue;
    if (_done || text == null) return;
    _done = true;
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Scan a QR code'),
      actions: [
        ValueListenableBuilder(
          valueListenable: _controller,
          builder: (context, state, _) =>
              state.torchState == TorchState.unavailable
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Light',
                  isSelected: state.torchState == TorchState.on,
                  icon: const Icon(Icons.flashlight_off_outlined),
                  selectedIcon: const Icon(Icons.flashlight_on),
                  onPressed: _controller.toggleTorch,
                ),
        ),
      ],
    ),
    body: MobileScanner(
      controller: _controller,
      onDetect: _onDetect,
      errorBuilder: (context, error) => EmptyState(
        icon: Icons.no_photography_outlined,
        title: 'The camera is not available',
        text: error.errorCode == MobileScannerErrorCode.permissionDenied
            ? 'Allow camera access for this app in the system settings, '
                  'or paste the link instead.'
            : 'Paste the link instead.',
      ),
    ),
  );
}
