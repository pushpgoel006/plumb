import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Point the camera at a packet's barcode; pops with the code it reads.
class BarcodeScanScreen extends StatefulWidget {
  const BarcodeScanScreen({super.key});

  @override
  State<BarcodeScanScreen> createState() => _BarcodeScanScreenState();
}

class _BarcodeScanScreenState extends State<BarcodeScanScreen> {
  final _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
    ],
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    final code = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (code == null) return;
    _done = true;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Fixed.slate,
      appBar: AppBar(
        backgroundColor: Fixed.slate,
        foregroundColor: Fixed.chalk,
        title: Text('Scan a barcode', style: AppType.heading.copyWith(color: Fixed.chalk)),
      ),
      body: Stack(
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          Center(
            child: Container(
              width: 280,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(color: Fixed.accent, width: 3),
                borderRadius: BorderRadius.circular(Radii.inner),
              ),
            ),
          ),
          Positioned(
            left: Space.gutter,
            right: Space.gutter,
            bottom: Space.xxl,
            child: Text(
              'Fit the barcode inside the box. The product is looked up on Open Food Facts.',
              textAlign: TextAlign.center,
              style: AppType.body.copyWith(color: Fixed.chalk),
            ),
          ),
        ],
      ),
    );
  }
}
