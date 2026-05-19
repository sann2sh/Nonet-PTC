import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import '/helpers/connection_status.dart';
import 'dart:async';

// --- Color Palette (as before) ---
const Color kPrimary = Color(0xFF3949ab); // Indigo[600]
const Color kAccent = Color(0xFF90caf9); // Blue[200]
const Color kCardBg = Color(0xFFe3eafc);
const Color kBg = Color(0xFFedf2fb);
const Color kText = Color(0xFF283149);
const API_URL = "https://api.nonetpay.example.com/nonet/";

// --- Preferred Input Width ---
const double inputFieldWidth = 280;

class SignupPage extends StatefulWidget {
  const SignupPage({super.key});
  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final usernameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final otpController = TextEditingController();

  bool? _isOnline;
  late StreamSubscription<bool> _statusSubscription;

  @override
  void initState() {
    super.initState();
    // Listen to global online/offline status
    _isOnline = ConnectionStatus().isOnline;
    _statusSubscription = ConnectionStatus().statusStream.listen((online) {
      setState(() {
        _isOnline = online;
      });
    });
  }

  @override
  void dispose() {
    _statusSubscription.cancel();
    super.dispose();
  }

  Future<void> showDialogBox(String title, String content) {
    return showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title, style: GoogleFonts.nunito(color: kPrimary)),
        content: Text(content, style: GoogleFonts.nunito()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  Future<void> sendOtp() async {
    if (_isOnline == true) {
      final username = usernameController.text.trim();
      final email = emailController.text.trim();
      final password = passwordController.text.trim();
      if (username.isEmpty || email.isEmpty || password.isEmpty) {
        showDialogBox("Error", "Please fill all fields");
        return;
      }
      final hashedPassword = sha256.convert(utf8.encode(password)).toString();
      try {
        final response = await http.post(
          Uri.parse('${API_URL}signup.php'),
          body: {
            "username": username,
            "email": email,
            "password": hashedPassword,
          },
        );
        final result = response.body.trim();
        if (result == 'otp_sent') {
          showDialogBox("OTP Sent", "Check your email for the OTP");
        } else {
          showDialogBox("Error", result);
        }
      } catch (e) {
        showDialogBox("Error", e.toString());
      }
    } else {
      showDialogBox("Error", "No Internet Connection");
    }
  }

  Future<void> verifySignup() async {
    final username = usernameController.text.trim();
    final otp = otpController.text.trim();
    if (otp.isEmpty) {
      showDialogBox("Error", "Enter OTP to verify");
      return;
    }

    if (_isOnline == false) {
      showDialogBox("Error", "No Internet Connection");
      return;
    }
    try {
      final response = await http.post(
        Uri.parse('${API_URL}verify_otp.php'),
        body: {
          "username": username,
          "otp": otp,
        },
      );
      final result = response.body.trim();
      if (result == 'success') {
        await showDialogBox("Signup Success", "You can now login");
        emailController.clear();
        passwordController.clear();
        otpController.clear();
        Navigator.pop(context);
      } else {
        showDialogBox("Error", result);
      }
    } catch (e) {
      showDialogBox("Error", e.toString());
    }
  }

  void goBackToLogin() {
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: Stack(
        children: [
          // Decorative background elements
          Positioned(
            top: -80,
            left: -80,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kPrimary.withOpacity(0.05),
              ),
            ),
          ),
          Positioned(
            bottom: -120,
            right: -120,
            child: Container(
              width: 350,
              height: 350,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kAccent.withOpacity(0.08),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 20),
                    // Logo/Title Section
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 8),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: kPrimary.withOpacity(0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.person_add_rounded,
                              color: kPrimary,
                              size: 25,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            "NONET",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.nunito(
                              color: kPrimary,
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 6,
                              height: 1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "Create your account",
                            style: GoogleFonts.nunito(
                              color: kText.withOpacity(0.7),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Signup Card
                    Container(
                      decoration: BoxDecoration(
                        color: kCardBg,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: [
                          BoxShadow(
                            color: kPrimary.withOpacity(0.15),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Header

                            const SizedBox(height: 12),
                            Text(
                              "Sign Up",
                              textAlign: TextAlign.center,
                              style: GoogleFonts.nunito(
                                color: kPrimary,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "Fill in your details to get started",
                              textAlign: TextAlign.center,
                              style: GoogleFonts.nunito(
                                color: kText.withOpacity(0.6),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 14),
                            // Username Field
                            TextField(
                              controller: usernameController,
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white,
                                hintText: "Username",
                                prefixIcon: Icon(Icons.person_outline_rounded,
                                    color: kPrimary),
                                hintStyle: GoogleFonts.nunito(
                                  fontSize: 15,
                                  color: kText.withOpacity(0.5),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(
                                      color: kPrimary.withOpacity(0.2)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(
                                      color: kPrimary.withOpacity(0.2)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide:
                                      BorderSide(color: kPrimary, width: 2),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 18),
                              ),
                              style: GoogleFonts.nunito(
                                  fontSize: 15,
                                  color: kText,
                                  fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 14),
                            // Email Field
                            TextField(
                              controller: emailController,
                              keyboardType: TextInputType.emailAddress,
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white,
                                hintText: "Email",
                                prefixIcon:
                                    Icon(Icons.email_outlined, color: kPrimary),
                                hintStyle: GoogleFonts.nunito(
                                  fontSize: 15,
                                  color: kText.withOpacity(0.5),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(
                                      color: kPrimary.withOpacity(0.2)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(
                                      color: kPrimary.withOpacity(0.2)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide:
                                      BorderSide(color: kPrimary, width: 2),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 18),
                              ),
                              style: GoogleFonts.nunito(
                                  fontSize: 15,
                                  color: kText,
                                  fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 14),
                            // Password Field
                            TextField(
                              controller: passwordController,
                              obscureText: true,
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white,
                                hintText: "Password",
                                prefixIcon: Icon(Icons.lock_outline_rounded,
                                    color: kPrimary),
                                hintStyle: GoogleFonts.nunito(
                                  fontSize: 15,
                                  color: kText.withOpacity(0.5),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(
                                      color: kPrimary.withOpacity(0.2)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(
                                      color: kPrimary.withOpacity(0.2)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide:
                                      BorderSide(color: kPrimary, width: 2),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 18),
                              ),
                              style: GoogleFonts.nunito(
                                  fontSize: 15,
                                  color: kText,
                                  fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 14),
                            // Send OTP Button
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: kPrimary.withOpacity(0.3),
                                    blurRadius: 12,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: kPrimary,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 18),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  elevation: 0,
                                ),
                                onPressed: sendOtp,
                                child: Text(
                                  "Send OTP",
                                  style: GoogleFonts.nunito(
                                    fontSize: 15,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            // OTP Field
                            Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                TextField(
                                  controller: otpController,
                                  keyboardType: TextInputType.number,
                                  maxLength: 6,
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: Colors.white,
                                    hintText: "Enter OTP",
                                    counterText: "",
                                    hintStyle: GoogleFonts.nunito(
                                      fontSize: 15,
                                      color: kText.withOpacity(0.5),
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      borderSide: BorderSide(
                                          color: kPrimary.withOpacity(0.2)),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      borderSide: BorderSide(
                                          color: kPrimary.withOpacity(0.2)),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      borderSide:
                                          BorderSide(color: kPrimary, width: 2),
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 20, vertical: 18),
                                  ),
                                  style: GoogleFonts.nunito(
                                      fontSize: 15,
                                      color: kText,
                                      fontWeight: FontWeight.w500),
                                  textAlign: TextAlign.center,
                                ),
                                Positioned(
                                  left: 16,
                                  child:
                                      Icon(Icons.pin_outlined, color: kPrimary),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            // Register Button
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: kPrimary.withOpacity(0.3),
                                    blurRadius: 12,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: kPrimary,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 18),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  elevation: 0,
                                ),
                                onPressed: verifySignup,
                                child: Text(
                                  "Register",
                                  style: GoogleFonts.nunito(
                                    fontSize: 15,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            // Divider
                            Row(
                              children: [
                                Expanded(
                                    child:
                                        Divider(color: kText.withOpacity(0.2))),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16),
                                  child: Text(
                                    "OR",
                                    style: GoogleFonts.nunito(
                                      color: kText.withOpacity(0.5),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Expanded(
                                    child:
                                        Divider(color: kText.withOpacity(0.2))),
                              ],
                            ),
                            const SizedBox(height: 14),
                            // Back to Login
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  "Already have an account? ",
                                  style: GoogleFonts.nunito(
                                    color: kText.withOpacity(0.7),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                TextButton(
                                  onPressed: goBackToLogin,
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 4),
                                  ),
                                  child: Text(
                                    "Sign In",
                                    style: GoogleFonts.nunito(
                                      color: kPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
