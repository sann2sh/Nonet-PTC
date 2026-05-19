import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import '../secure_storage/secure_storage.dart';

class TopupPage extends StatefulWidget {
  const TopupPage({super.key});

  @override
  State<TopupPage> createState() => _TopupPageState();
}

class _TopupPageState extends State<TopupPage> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();
  bool _isLoading = false;
  String? _statusMessage;
  Color _statusColor = Colors.indigo;

  // Modal State
  bool _showModal = false;
  String? _orderId;
  String? _displayAmount;
  int _secondsRemaining = 300;
  Timer? _timer;
  StreamSubscription? _sseSubscription;
  bool _paymentVerified = false;
  String _modalStatusMessage = "Waiting for payment...";
  Color _modalStatusColor = const Color(0xFF555555);

  final String _baseUrl = 'https://api.nonetpay.example.com/nonet/fonepay-topup';

  @override
  void initState() {
    super.initState();
    _loadUsername();
  }

  Future<void> _loadUsername() async {
    String? storedUser = await user_secureStorage.read(key: 'username');
    if (storedUser != null) {
      setState(() {
        _usernameController.text = storedUser;
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sseSubscription?.cancel();
    _usernameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _sendTopup() async {
    final username = _usernameController.text.trim();
    final amountStr = _amountController.text.trim();

    if (username.isEmpty || amountStr.isEmpty) {
      setState(() {
        _statusMessage = "Error: Username and amount are required.";
        _statusColor = Colors.red;
      });
      return;
    }

    final amount = double.tryParse(amountStr);
    if (amount == null || amount <= 0) {
      setState(() {
        _statusMessage = "Error: Invalid amount.";
        _statusColor = Colors.red;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _statusMessage = "Generating Order...";
      _statusColor = Colors.indigo;
    });

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/create_order.php'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username, 'amount': amount}),
      );

      final data = jsonDecode(response.body);

      if (data['status'] == 'success') {
        setState(() {
          _statusMessage = "";
          _isLoading = false;
          _orderId = data['order_id'].toString();
          _displayAmount = data['display_amount'].toString();
          _showModal = true;
          _paymentVerified = false;
          _modalStatusMessage = "Waiting for payment...";
          _modalStatusColor = const Color(0xFF555555);
        });
        _startTimer();
        _listenForPayment(_orderId!);
      } else {
        setState(() {
          _statusMessage = "Error: ${data['message']}";
          _statusColor = Colors.red;
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _statusMessage = "Error: $e";
        _statusColor = Colors.red;
        _isLoading = false;
      });
    }
  }


  void _startTimer() {
    _secondsRemaining = 300;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        timer.cancel();
      }
    });
  }

  void _listenForPayment(String orderId) {
    _sseSubscription?.cancel();

    // Using a manual HTTP request to stream SSE since we don't have a dedicated package
    // and we want to keep it simple.
    final request = http.Request('GET', Uri.parse('$_baseUrl/payment_events.php?order_id=$orderId'));
    request.headers['Cache-Control'] = 'no-cache';
    request.headers['Accept'] = 'text/event-stream';

    http.Client().send(request).then((response) {
      final stream = response.stream.transform(const Utf8Decoder()).transform(const LineSplitter());
      _sseSubscription = stream.listen((line) {
        if (line.startsWith("data: ")) {
          final jsonStr = line.substring(6);
          try {
            final data = jsonDecode(jsonStr);
            if (data['status'] == 'success') {
              _handlePaymentSuccess(data['message']);
            } else if (data['status'] == 'failed') {
               _handlePaymentFailure();
            }
          } catch (_) {
            // Heartbeat or invalid json, ignore
          }
        }
      }, onError: (e) {
        // debugPrint("SSE Error: $e");
      });
    });
  }

  void _handlePaymentSuccess(String message) {
    _timer?.cancel();
    _sseSubscription?.cancel();
    if (mounted) {
      setState(() {
        _paymentVerified = true;
      });
      // Close modal and show success after delay
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) {
          setState(() {
            _showModal = false;
          });
          _showSuccessDialog();
        }
      });
    }
  }

  void _handlePaymentFailure() {
    _timer?.cancel();
    _sseSubscription?.cancel();
     if (mounted) {
      setState(() {
        // You could show a failure state in the modal
        // For now just closing or showing error status
        _statusMessage = "Payment Failed";
        _statusColor = Colors.red;
      });
    }
  }

  Future<void> _manualCheck() async {
    if (_orderId == null) return;

    setState(() {
      _statusMessage = "Checking payment status...";
      _statusColor = Colors.indigo;
    });

    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/check_status.php?order_id=$_orderId'),
      );
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'success') {
          final orderStatus = data['order_status'];
          if (orderStatus == 'success') {
             _handlePaymentSuccess("Payment Verified Manually");
          } else {
             // If failed or pending
             setState(() {
               _modalStatusMessage = "Payment Not Received";
               _modalStatusColor = Colors.red;
             });
             // Revert message after 2 seconds
             Future.delayed(const Duration(seconds: 2), () {
               if (mounted && !_paymentVerified) {
                 setState(() {
                   _modalStatusMessage = "Waiting for payment...";
                   _modalStatusColor = const Color(0xFF555555);
                 });
               }
             });
          }
        }
      }
    } catch (e) {
      // debugPrint("Manual check failed: $e");
    }
  }

  void _closeModal() {
    setState(() {
      _showModal = false;
    });
    _timer?.cancel();
    _sseSubscription?.cancel();
  }

  void _showSuccessDialog() {
    // Auto-close and return to dashboard after 3 seconds
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted && Navigator.canPop(context)) {
        Navigator.of(context).pop(); // Close Dialog
        if (mounted && Navigator.canPop(context)) {
          Navigator.of(context).pop(); // Close Page (Return to Dashboard)
        }
      }
    });

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF303F9F), width: 2)
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60, height: 60,
              decoration: const BoxDecoration(
                color: Color(0xFF303F9F),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 30),
            ),
            const SizedBox(height: 15),
            const Text("Success!", style: TextStyle(color: Color(0xFF303F9F), fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text("Payment Received.", style: TextStyle(color: Colors.grey, fontSize: 16)),
            const SizedBox(height: 5),
            Text.rich(
              TextSpan(
                text: "Account Credited: ",
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                children: [
                  TextSpan(text: "Rs $_displayAmount", style: const TextStyle(color: Color(0xFF303F9F)))
                ]
              )
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF303F9F),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                onPressed: () {
                  Navigator.of(ctx).pop(); // Close Dialog
                  Navigator.of(context).pop(); // Close Page
                }, 
                child: const Text("OK", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))
              ),
            )
          ],
        ),
      ),
    );
  }

  String get _timerString {
    final minutes = (_secondsRemaining / 60).floor().toString().padLeft(2, '0');
    final seconds = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return "$minutes:$seconds";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: Text(
          "Topup Balance",
          style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: const Color(0xFF303F9F),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Container(
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.all(30),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 15, offset: Offset(0, 4))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                   Text("Topup Panel", style: GoogleFonts.roboto(fontSize: 24, fontWeight: FontWeight.bold, color: const Color(0xFF303F9F))),
                   const SizedBox(height: 30),
                   
                   Text("Username", style: GoogleFonts.roboto(fontWeight: FontWeight.w500)),
                   const SizedBox(height: 5),
                   TextField(
                     controller: _usernameController,
                     readOnly: true, // Made read-only
                     decoration: InputDecoration(
                       filled: true,
                       fillColor: Colors.grey[100],
                       border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                       contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                     ),
                   ),
                   const SizedBox(height: 20),

                                      Text("Amount", style: GoogleFonts.roboto(fontWeight: FontWeight.w500)),
                   const SizedBox(height: 5),
                   TextField(
                     controller: _amountController,
                     keyboardType: TextInputType.number,
                     decoration: InputDecoration(
                       hintText: "Enter amount",
                       border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                       contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                     ),
                   ),
                   const SizedBox(height: 20),

                   Text("Payment Method", style: GoogleFonts.roboto(fontWeight: FontWeight.w500)),
                   const SizedBox(height: 10),
                   Container(
                     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                     decoration: BoxDecoration(
                       border: Border.all(color: const Color(0xFF303F9F), width: 2),
                       borderRadius: BorderRadius.circular(8),
                       color: const Color(0xFFE8EAF6) // Light indigo tint
                     ),
                     child: Row(
                       children: [
                         Radio(value: 1, groupValue: 1, onChanged: (val){}, activeColor: const Color(0xFF303F9F)),
                         Image.asset('assets/logo.png', height: 24, errorBuilder: (c,e,s)=>const Text("Fonepay")),
                         const SizedBox(width: 10),
                         const Text("", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                       ],
                     ),
                   ),
                   const SizedBox(height: 20),



                   SizedBox(
                     width: double.infinity,
                     child: ElevatedButton(
                       onPressed: _isLoading ? null : _sendTopup,
                       style: ElevatedButton.styleFrom(
                         backgroundColor: const Color(0xFF303F9F), 
                         padding: const EdgeInsets.all(12),
                         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                         disabledBackgroundColor: Colors.grey,
                       ),
                       child: _isLoading 
                         ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                         : const Text("Send Topup Request", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Colors.white)),
                     ),
                   ),

                   if (_statusMessage != null && _statusMessage!.isNotEmpty)
                     Padding(
                       padding: const EdgeInsets.only(top: 25),
                       child: Text(_statusMessage!, style: TextStyle(color: _statusColor, fontWeight: FontWeight.w500)),
                     )
                ],
              ),
            ),
          ),

          // Modal Overlay
          if (_showModal)
            Container(
              color: Colors.black54,
              alignment: Alignment.center,
              child: Container(
                width: MediaQuery.of(context).size.width * 0.9,
                constraints: const BoxConstraints(maxWidth: 400),
                padding: const EdgeInsets.all(25),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF303F9F), width: 2), // Blue Border
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 30, offset: Offset(0, 10))],
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Align(
                        alignment: Alignment.topRight,
                        child: GestureDetector(
                          onTap: _closeModal,
                          child: const Icon(Icons.close, color: Colors.grey, size: 28),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Image.asset('assets/logo.png', height: 30, errorBuilder: (c,e,s) => const Text("Fonepay"))
                      ),
                      const SizedBox(height: 15),
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 10),
                        child: Image.asset('assets/img.png', width: 200, height: 200, errorBuilder: (c,e,s) => const Icon(Icons.qr_code, size: 100)),
                      ),
                      Text("QR will expire in $_timerString", style: const TextStyle(color: Color(0xFF303F9F), fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 10),

                      Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8EAF6), // Light Indigo
                          borderRadius: BorderRadius.circular(8)
                        ),
                         child: Row(
                           children: [
                             Expanded(
                               child: Column(
                                 children: [
                                   const Text("AMOUNT", style: TextStyle(fontSize: 12, color: Color(0xFF303F9F), fontWeight: FontWeight.bold)),
                                   Text("Rs $_displayAmount", style: const TextStyle(fontSize: 20, color: Color(0xFFD32F2F), fontWeight: FontWeight.bold)),
                                 ],
                               ),
                             ),
                             Container(width: 1, height: 40, color: Colors.indigo.shade100),
                             Expanded(
                               child: Column(
                                 children: [
                                   const Text("REMARKS", style: TextStyle(fontSize: 12, color: Color(0xFF303F9F), fontWeight: FontWeight.bold)),
                                   Text("$_orderId", style: const TextStyle(fontSize: 20, color: Color(0xFF303F9F), fontWeight: FontWeight.bold)),
                                 ],
                               ),
                             ),
                           ],
                         ),
                      ),
                      const SizedBox(height: 20),
                      
                      const Align(alignment: Alignment.centerLeft, child: Text("Steps to complete payment:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF555555)))),
                      const SizedBox(height: 5),
                      _buildStep("Scan this QR using any Mobile Banking or wallets"),
                       Container(
                         margin: const EdgeInsets.symmetric(vertical: 5),
                         padding: const EdgeInsets.all(8),
                         decoration: BoxDecoration(
                           color: Colors.yellow[100],
                           borderRadius: BorderRadius.circular(4),
                           border: Border.all(color: Colors.orange)
                         ),
                         child: Column(
                           crossAxisAlignment: CrossAxisAlignment.start,
                           children: [
                              const Text("⚠ IMPORTANT", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontSize: 12)),
                              const SizedBox(height: 4),
                              Row(
                               crossAxisAlignment: CrossAxisAlignment.start,
                               children: [
                                 const Text("✓ ", style: TextStyle(color: Color(0xFF00C853), fontWeight: FontWeight.bold)),
                                 Expanded(child: Text.rich(TextSpan(text: "Enter Amount: ", style: const TextStyle(fontSize: 13, color: Colors.black87), children: [
                                   TextSpan(text: "Rs $_displayAmount", style: const TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.bold)),
                                   const TextSpan(text: " and Remarks: "),
                                   TextSpan(text: "$_orderId", style: const TextStyle(color: Color(0xFF303F9F), fontWeight: FontWeight.bold)),
                                 ]))),
                               ],
                             ),
                           ],
                         ),
                       ),
                      _buildStep("Complete the payment"),
                      
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _paymentVerified ? null : _manualCheck,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _paymentVerified ? const Color(0xFF4CAF50) : const Color(0xFF303F9F),
                            padding: const EdgeInsets.all(12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                          child: Text(_paymentVerified ? "Verified" : "Check Payment Status", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        ),
                      ),
                      
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          _paymentVerified ? "✓ Payment Verified!" : _modalStatusMessage,
                          style: TextStyle(
                            color: _paymentVerified ? Colors.green : _modalStatusColor,
                            fontWeight: _paymentVerified ? FontWeight.bold : FontWeight.normal,
                            fontSize: 13
                          )
                        ),
                      )

                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStep(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("✓ ", style: TextStyle(color: Color(0xFF00C853), fontWeight: FontWeight.bold)),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, color: Color(0xFF555555)))),
        ],
      ),
    );
  }
}
