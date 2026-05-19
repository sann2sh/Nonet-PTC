import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '/dashboard/dollarsign_background.dart'; // Adjust as needed
import '/secure_storage/secure_storage.dart';

class PaymentProcessingPage extends StatefulWidget {
  final Map<String, dynamic> payload;

  const PaymentProcessingPage({
    super.key,
    required this.payload,
  });

  @override
  State<PaymentProcessingPage> createState() => _PaymentProcessingPageState();
}

class _PaymentProcessingPageState extends State<PaymentProcessingPage> {
  bool _hasSent = false;
  bool? _isSuccess;
  String _message = "";
  Timer? _autoNavTimer;

  @override
  void initState() {
    super.initState();
    _sendPayment();
  }

  @override
  void dispose() {
    _autoNavTimer?.cancel();
    super.dispose();
  }

  Future<void> _sendPayment() async {
    if (_hasSent) return;
    _hasSent = true;

    // Read username from secure storage
    String? username = await user_secureStorage.read(
        key: 'username'); // or whatever your key is

    // If username not found, handle error
    if (username == null || username.isEmpty) {
      setState(() {
        _isSuccess = false;
        _message = "User not logged in or username not found!";
      });
      _autoStartReturnTimer();
      return;
    }

    // Clone the QR payload & add secondparty
    final Map<String, dynamic> payloadToSend =
        Map<String, dynamic>.from(widget.payload);
    payloadToSend["secondparty"] = username;
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);

    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    print(payloadToSend);
    

    const String apiUrl =
        'https://api.nonetpay.example.com/nonet/server_verify.php';

    try {
      final response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payloadToSend),
      );
      final replyJson = json.decode(response.body);

      if (mounted) {
        if (replyJson["status"] == "success") {
          setState(() {
            _isSuccess = true;
            _message =
                replyJson["msg"]?.toString() ?? "Transaction successful!";
          });
        } else {
          setState(() {
            _isSuccess = false;
            _message = replyJson["msg"]?.toString() ?? "Unknown error";
          });
        }
        _autoStartReturnTimer();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSuccess = false;
          _message = "Failed to contact server.";
        });
        _autoStartReturnTimer();
      }
    }
  }

  void _autoStartReturnTimer() {
    _autoNavTimer?.cancel();
    _autoNavTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (_isSuccess == true) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle_rounded,
              color: Colors.green, size: 120),
          const SizedBox(height: 32),
          Text(
            _message.isNotEmpty ? _message : "Transaction Successful!",
            style: const TextStyle(
              fontSize: 28,
              color: Color.fromARGB(255, 48, 63, 159),
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          const Text(
            "Returning to dashboard in 10 seconds...",
            style: TextStyle(fontSize: 16, color: Colors.black54),
          ),
        ],
      );
    } else if (_isSuccess == false) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cancel_rounded,
              color: Color.fromARGB(255, 167, 11, 0), size: 120),
          const SizedBox(height: 32),
          Text(
            _message.isNotEmpty ? _message : "Transaction Failed!",
            style: const TextStyle(
              fontSize: 24,
              color: Color.fromARGB(255, 167, 11, 0),
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          const Text(
            "Returning to dashboard in 10 seconds...",
            style: TextStyle(fontSize: 16, color: Colors.black54),
          ),
        ],
      );
    } else {
      content = const CircularProgressIndicator();
    }

    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 206, 214, 223),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Processing Payment!',
          style: TextStyle(color: Color.fromARGB(255, 48, 63, 159)),
        ),
        iconTheme: const IconThemeData(color: Color.fromARGB(255, 48, 63, 159)),
      ),
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          const DollarScribbleBackground(),
          Center(child: content),
        ],
      ),
    );
  }
}
