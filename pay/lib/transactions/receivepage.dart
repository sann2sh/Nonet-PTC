import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'processing.dart';

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({Key? key}) : super(key: key);

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  String? scannedValue;
  bool _dialogShowing = false; // Prevent multiple dialogs

  // We'll store the parsed JSON here for use in the next page.
  Map<String, dynamic>? validPayload;

  final MobileScannerController controller = MobileScannerController(
    formats: [BarcodeFormat.qrCode],
  );

  void _onDetect(BarcodeCapture capture) async {
  if (_dialogShowing) return; // Avoid multiple dialogs per scan

  final qr = capture.barcodes.firstWhere(
    (b) => b.format == BarcodeFormat.qrCode,
    orElse: () => capture.barcodes.firstOrNull ?? Barcode(rawValue: null),
  );

  if (qr.rawValue != null && mounted) {
    setState(() {
      scannedValue = qr.rawValue;
    });

    bool isValid = false;
    Map<String, dynamic>? decoded;
    try {
      decoded = json.decode(qr.rawValue!);
      if (decoded is Map<String, dynamic> &&
          decoded.containsKey("username") &&
          decoded.containsKey("amount") &&
          decoded.containsKey("timestamp") &&
          decoded.containsKey("signature")) {
        isValid = true;
      }
    } catch (_) {
      isValid = false;
    }

    if (isValid) {
      await controller.stop(); // <<< STOP THE SCANNER BEFORE NAVIGATION
      validPayload = decoded!; // Store the valid JSON
      if (mounted) {
        Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (context) => PaymentProcessingPage(payload: validPayload!),
        ));
      }
    } else {
      _dialogShowing = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text("Invalid QR"),
          content: const Text("This QR does not contain a valid payment token."),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _dialogShowing = false;
              },
              child: const Text("OK"),
            ),
          ],
        ),
      );
    }
  }
}

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: Color.fromARGB(255, 48, 63, 159),title: const Text('Scan a Payment Token',style: TextStyle(color: Colors.white),)),
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          MobileScanner(
            controller: controller,
            onDetect: _onDetect,
          ),
          // You can remove the scannedValue display if you want it hidden
        ],
      ),
    );
  }
}
