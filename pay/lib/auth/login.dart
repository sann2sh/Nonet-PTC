import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import 'signup.dart';
import 'forgot_password.dart';
import '/welcome/welcome.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'dart:async';
import '/helpers/connection_status.dart';
import '/helpers/status.dart';
import '/secure_storage/secure_storage.dart';
import 'user_check.dart'; // Import your checker class
import '/Welcome/register.dart';

// Color palette (Adjust as needed)
const Color kPrimary = Color(0xFF3949ab); // Indigo[600]
const Color kAccent = Color(0xFF90caf9); // Blue[200]
const Color kCardBg = Color(0xFFe3eafc); // Light blue tinted card
const Color kBg = Color(0xFFedf2fb); // Very light background
const Color kText = Color(0xFF283149); // Dark text

const API_URL = "https://api.nonetpay.example.com/nonet/";

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();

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
    usernameController.dispose();
    passwordController.dispose();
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

  Future<void> login() async {
    final username = usernameController.text.trim();
    final password = passwordController.text.trim();

    if (username.isEmpty || password.isEmpty) {
      showDialogBox("Error", "Please enter all fields");
      return;
    }

    final hashedPassword = sha256.convert(utf8.encode(password)).toString();
    showLoadingDialog();

    // Check internet connectivity
    final connectivityResult = await Connectivity().checkConnectivity();
    print(connectivityResult);

    if (_isOnline == true) {
      // ONLINE LOGIN
      try {
        final response = await http.post(
          Uri.parse('${API_URL}login.php'),
          body: {"username": username, "password": hashedPassword},
        );
        Navigator.of(context).pop(); // Dismiss loading
        final result = response.body.trim();
        if (result == 'success') {
          await user_secureStorage.write(key: 'username', value: username);
          await user_secureStorage.write(
              key: 'password_hash', value: hashedPassword);
          await user_secureStorage.write(key: 'user_logged_in', value: "True");
          // Store for offline login
          usernameController.clear();
          passwordController.clear();
          showLoadingDialog();
          final checker = UserChecker();
          final passed = await checker.performChecks(username);

          if (passed) {
            Navigator.of(context).pop(); // Dismiss loading
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => WelcomePage(username: username),
              ),
            );
          } else {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => NewUserPage(username: username),
              ),
            );
          }
        } else {
          showDialogBox("Login Failed", result);
        }
      } catch (e) {
        Navigator.of(context).pop();
        showDialogBox("Error", e.toString());
      }
    } else if (_isOnline == false) {
      // OFFLINE LOGIN
      try {
        final storedUsername = await user_secureStorage.read(key: 'username');
        final storedHash = await user_secureStorage.read(key: 'password_hash');

        Navigator.of(context).pop(); // Dismiss loading

        if (username == storedUsername && hashedPassword == storedHash) {
          usernameController.clear();
          passwordController.clear();
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => WelcomePage(username: username),
            ),
          );
        } else {
          showDialogBox(
              "Offline Login Failed", "Invalid credentials (offline mode)");
        }
      } catch (e) {
        Navigator.of(context).pop();
        showDialogBox("Offline Login Error", e.toString());
      }
    } else {
      showDialogBox("Please wait...", "Checking connection status.");
    }
  }

  void goToSignup() {
    Navigator.of(context).push(_createRouteToSignup());
  }

  void goToForgotPassword() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const ForgotPasswordPage(),
      ),
    );
  }

  Route _createRouteToSignup() {
    return PageRouteBuilder(
      pageBuilder: (context, animation, secondaryAnimation) =>
          const SignupPage(),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        const begin = Offset(1.0, 0.0); // right to left
        const end = Offset.zero;
        const curve = Curves.easeInOut;
        final tween =
            Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
        return SlideTransition(
          position: animation.drive(tween),
          child: child,
        );
      },
      transitionDuration: const Duration(
          milliseconds: 350), // Optional, for more visible effect
    );
  }

  void showLoadingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Center(
        child: Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Padding(
            padding: EdgeInsets.all(24.0),
            child: CircularProgressIndicator(color: kPrimary),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: Stack(
        children: [
          ConnectionStatusDot(isOnline: _isOnline),
          // Decorative background elements
          Positioned(
            top: -100,
            right: -100,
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
            left: -150,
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
                              Icons.account_balance_wallet_rounded,
                              color: kPrimary,
                              size: 36,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            "NONET",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.nunito(
                              color: kPrimary,
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 6,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Welcome back",
                            style: GoogleFonts.nunito(
                              color: kText.withOpacity(0.7),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    LoginCard(
                      usernameController: usernameController,
                      passwordController: passwordController,
                      onLogin: login,
                      onGoToSignup: goToSignup,
                      onForgotPassword: goToForgotPassword,
                    ),
                    const SizedBox(height: 16),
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

class LoginCard extends StatelessWidget {
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final VoidCallback onLogin;
  final VoidCallback onGoToSignup;
  final VoidCallback onForgotPassword;
  const LoginCard({
    Key? key,
    required this.usernameController,
    required this.passwordController,
    required this.onLogin,
    required this.onGoToSignup,
    required this.onForgotPassword,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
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
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: kPrimary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.lock_rounded, color: kPrimary, size: 24),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              "Sign In",
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(
                color: kPrimary,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "Enter your credentials to continue",
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(
                color: kText.withOpacity(0.6),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),
            // Username Field
            TextField(
              controller: usernameController,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                hintText: "Username",
                prefixIcon: Icon(Icons.person_outline_rounded, color: kPrimary),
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
            // Password Field
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                hintText: "Password",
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
            const SizedBox(height: 12),
            // Forgot Password
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onForgotPassword,
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                ),
                child: Text(
                  "Forgot Password?",
                  style: GoogleFonts.nunito(
                    color: kPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            // Login Button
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
                onPressed: onLogin,
                child: Text(
                  "Sign In",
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
            // Divider
            Row(
              children: [
                Expanded(child: Divider(color: kText.withOpacity(0.2))),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    "OR",
                    style: GoogleFonts.nunito(
                      color: kText.withOpacity(0.5),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: kText.withOpacity(0.2))),
              ],
            ),
            const SizedBox(height: 12),
            // Sign Up Link
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  "Don't have an account? ",
                  style: GoogleFonts.nunito(
                    color: kText.withOpacity(0.7),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextButton(
                  onPressed: onGoToSignup,
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  ),
                  child: Text(
                    "Sign Up",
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
    );
  }
}
