import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import '/helpers/connection_status.dart';
import '/helpers/status.dart';

const Color kPrimary = Color(0xFF3949ab);
const Color kAccent = Color(0xFF90caf9);
const Color kCardBg = Color(0xFFe3eafc);
const Color kBg = Color(0xFFedf2fb);
const Color kText = Color(0xFF283149);

const API_URL = "https://api.nonetpay.example.com/nonet/";

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool? _isOnline;
  String? _email;
  bool _otpSent = false;
  bool _otpVerified = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _isOnline = ConnectionStatus().isOnline;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _showDialog(String title, String content) {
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

  Future<void> _sendOTP() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showDialog("Error", "Please enter your email address");
      return;
    }

    // Basic email validation
    if (!email.contains('@') || !email.contains('.')) {
      _showDialog("Error", "Please enter a valid email address");
      return;
    }

    if (_isOnline != true) {
      _showDialog("Error", "Internet connection required to reset password");
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final response = await http.post(
        Uri.parse('${API_URL}forgot_password.php'),
        body: {'email': email},
      );

      final result = response.body.trim();
      setState(() {
        _isLoading = false;
      });

      if (result == 'otp_sent') {
        setState(() {
          _email = email;
          _otpSent = true;
        });
        _showDialog("Success", "OTP has been sent to your registered email");
      } else {
        _showDialog("Error", result);
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      _showDialog("Error", e.toString());
    }
  }

  Future<void> _verifyOTP() async {
    final otp = _otpController.text.trim();
    if (otp.isEmpty) {
      _showDialog("Error", "Please enter the OTP");
      return;
    }

    if (_isOnline != true) {
      _showDialog("Error", "Internet connection required");
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final response = await http.post(
        Uri.parse('${API_URL}verify_reset_otp.php'),
        body: {
          'email': _email!,
          'otp': otp,
        },
      );

      final result = response.body.trim();
      setState(() {
        _isLoading = false;
      });

      if (result == 'otp_verified') {
        setState(() {
          _otpVerified = true;
        });
        _showDialog("Success", "OTP verified! Please enter your new password");
      } else {
        _showDialog("Error", result);
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      _showDialog("Error", e.toString());
    }
  }

  Future<void> _resetPassword() async {
    final newPassword = _newPasswordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    if (newPassword.isEmpty || confirmPassword.isEmpty) {
      _showDialog("Error", "Please enter all fields");
      return;
    }

    if (newPassword != confirmPassword) {
      _showDialog("Error", "Passwords do not match");
      return;
    }

    if (newPassword.length < 3) {
      _showDialog("Error", "Password must be at least 6 characters");
      return;
    }

    if (_isOnline != true) {
      _showDialog("Error", "Internet connection required");
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final hashedPassword =
          sha256.convert(utf8.encode(newPassword)).toString();
      final response = await http.post(
        Uri.parse('${API_URL}reset_password.php'),
        body: {
          'email': _email!,
          'new_password': hashedPassword,
        },
      );

      final result = response.body.trim();
      setState(() {
        _isLoading = false;
      });

      if (result == 'password_reset') {
        _showDialog("Success", "Password reset successfully!").then((_) {
          Navigator.pop(context);
        });
      } else {
        _showDialog("Error", result);
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      _showDialog("Error", e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(
          "Forgot Password",
          style: GoogleFonts.nunito(
            color: kPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: kPrimary,
      ),
      body: Stack(
        children: [
          ConnectionStatusDot(isOnline: _isOnline),
          // Decorative background elements
          Positioned(
            top: -100,
            left: -100,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kPrimary.withOpacity(0.05),
              ),
            ),
          ),
          Positioned(
            bottom: -150,
            right: -150,
            child: Container(
              width: 400,
              height: 400,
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
                    // Logo/Icon Section
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: kPrimary.withOpacity(0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.lock_reset_rounded,
                              color: kPrimary,
                              size: 48,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            "Reset Password",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.nunito(
                              color: kPrimary,
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _otpSent
                                ? (_otpVerified
                                    ? "Set your new password"
                                    : "Enter the OTP sent to your email")
                                : "Enter your email to receive OTP",
                            style: GoogleFonts.nunito(
                              color: kText.withOpacity(0.7),
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                    // Main Card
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
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Header Icon
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: kPrimary.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    _otpSent
                                        ? (_otpVerified
                                            ? Icons.vpn_key_rounded
                                            : Icons.pin_rounded)
                                        : Icons.email_outlined,
                                    color: kPrimary,
                                    size: 28,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            if (!_otpSent)
                              _EmailStep(
                                controller: _emailController,
                                onSendOTP: _sendOTP,
                                isLoading: _isLoading,
                              )
                            else if (!_otpVerified)
                              _OTPStep(
                                controller: _otpController,
                                onVerifyOTP: _verifyOTP,
                                onResendOTP: _sendOTP,
                                isLoading: _isLoading,
                              )
                            else
                              _PasswordStep(
                                newPasswordController: _newPasswordController,
                                confirmPasswordController:
                                    _confirmPasswordController,
                                onResetPassword: _resetPassword,
                                isLoading: _isLoading,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 30),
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

class _EmailStep extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSendOTP;
  final bool isLoading;

  const _EmailStep({
    required this.controller,
    required this.onSendOTP,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: "Registered Email",
            prefixIcon: Icon(Icons.email_outlined, color: kPrimary),
            hintStyle: GoogleFonts.nunito(
              fontSize: 16,
              color: kText.withOpacity(0.5),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary.withOpacity(0.2)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary.withOpacity(0.2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary, width: 2),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          ),
          style: GoogleFonts.nunito(
              fontSize: 16, color: kText, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 24),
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
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
            onPressed: isLoading ? null : onSendOTP,
            child: isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : Text(
                    "Send OTP",
                    style: GoogleFonts.nunito(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _OTPStep extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onVerifyOTP;
  final VoidCallback onResendOTP;
  final bool isLoading;

  const _OTPStep({
    required this.controller,
    required this.onVerifyOTP,
    required this.onResendOTP,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: "Enter OTP",
            prefixIcon: Icon(Icons.pin_outlined, color: kPrimary),
            counterText: "",
            hintStyle: GoogleFonts.nunito(
              fontSize: 16,
              color: kText.withOpacity(0.5),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary.withOpacity(0.2)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary.withOpacity(0.2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary, width: 2),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          ),
          style: GoogleFonts.nunito(
            fontSize: 20,
            color: kText,
            fontWeight: FontWeight.w600,
            letterSpacing: 4,
          ),
        ),
        const SizedBox(height: 24),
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
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
            onPressed: isLoading ? null : onVerifyOTP,
            child: isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : Text(
                    "Verify OTP",
                    style: GoogleFonts.nunito(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: isLoading ? null : onResendOTP,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            child: Text(
              "Resend OTP",
              style: GoogleFonts.nunito(
                color: kPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PasswordStep extends StatelessWidget {
  final TextEditingController newPasswordController;
  final TextEditingController confirmPasswordController;
  final VoidCallback onResetPassword;
  final bool isLoading;

  const _PasswordStep({
    required this.newPasswordController,
    required this.confirmPasswordController,
    required this.onResetPassword,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: newPasswordController,
          obscureText: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: "New Password",
            prefixIcon: Icon(Icons.lock_outline_rounded, color: kPrimary),
            hintStyle: GoogleFonts.nunito(
              fontSize: 16,
              color: kText.withOpacity(0.5),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary.withOpacity(0.2)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary.withOpacity(0.2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary, width: 2),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          ),
          style: GoogleFonts.nunito(
              fontSize: 16, color: kText, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: confirmPasswordController,
          obscureText: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: "Confirm Password",
            prefixIcon: Icon(Icons.lock_outline_rounded, color: kPrimary),
            hintStyle: GoogleFonts.nunito(
              fontSize: 16,
              color: kText.withOpacity(0.5),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary.withOpacity(0.2)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary.withOpacity(0.2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kPrimary, width: 2),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          ),
          style: GoogleFonts.nunito(
              fontSize: 16, color: kText, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 24),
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
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
            onPressed: isLoading ? null : onResetPassword,
            child: isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : Text(
                    "Reset Password",
                    style: GoogleFonts.nunito(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
