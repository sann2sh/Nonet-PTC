import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:local_auth/local_auth.dart';
import '/welcome/welcome.dart';
import '/helpers/connection_status.dart';
import '/helpers/status.dart';
import '/secure_storage/secure_storage.dart';
import 'user_check.dart';
import '/Welcome/register.dart';
import 'login.dart';

// Color palette
const Color kPrimary = Color(0xFF3949ab); // Indigo[600]
const Color kAccent = Color(0xFF90caf9); // Blue[200]
const Color kCardBg = Color(0xFFe3eafc); // Light blue tinted card
const Color kBg = Color(0xFFedf2fb); // Very light background
const Color kText = Color(0xFF283149); // Dark text

const API_URL = "https://api.nonetpay.example.com/nonet/";

class QuickLoginPage extends StatefulWidget {
  final String username;
  final Uint8List? profilePhotoBytes;

  const QuickLoginPage({
    super.key,
    required this.username,
    this.profilePhotoBytes,
  });

  @override
  State<QuickLoginPage> createState() => _QuickLoginPageState();
}

class _QuickLoginPageState extends State<QuickLoginPage> {
  final passwordController = TextEditingController();
  bool _obscurePassword = true;

  bool? _isOnline;
  late StreamSubscription<bool> _statusSubscription;
  final LocalAuthentication _localAuth = LocalAuthentication();
  bool _biometricsEnabled = false;
  bool _isCheckingBiometrics = true;

  @override
  void initState() {
    super.initState();
    _isOnline = ConnectionStatus().isOnline;
    _statusSubscription = ConnectionStatus().statusStream.listen((online) {
      setState(() {
        _isOnline = online;
      });
    });
    _checkBiometricsStatus();
    _attemptBiometricLogin();
  }

  Future<void> _checkBiometricsStatus() async {
    try {
      final biometricsEnabled =
          await user_secureStorage.read(key: 'biometrics_enabled');
      setState(() {
        _biometricsEnabled = biometricsEnabled == "True";
        _isCheckingBiometrics = false;
      });
    } catch (e) {
      setState(() {
        _biometricsEnabled = false;
        _isCheckingBiometrics = false;
      });
    }
  }

  Future<void> _attemptBiometricLogin() async {
    // Wait a bit for biometrics check to complete
    await Future.delayed(const Duration(milliseconds: 500));

    if (_biometricsEnabled) {
      try {
        final isAvailable = await _localAuth.canCheckBiometrics;
        final isDeviceSupported = await _localAuth.isDeviceSupported();

        if (isAvailable && isDeviceSupported) {
          final authenticated = await _localAuth.authenticate(
            localizedReason: 'Authenticate to login as ${widget.username}',
            options: const AuthenticationOptions(
              biometricOnly: true,
              stickyAuth: true,
            ),
          );

          if (authenticated && mounted) {
            // Biometric authentication successful, proceed with login
            await _proceedWithBiometricLogin();
          }
        }
      } catch (e) {
        // Biometric authentication failed or cancelled, user can use password
        print('Biometric authentication error: $e');
      }
    }
  }

  Future<void> _proceedWithBiometricLogin() async {
    // Get stored password hash and proceed with login
    try {
      final storedHash = await user_secureStorage.read(key: 'password_hash');
      if (storedHash == null) {
        return; // No stored password, require manual entry
      }

      showLoadingDialog();

      if (_isOnline == true) {
        // ONLINE LOGIN
        try {
          final response = await http.post(
            Uri.parse('${API_URL}login.php'),
            body: {"username": widget.username, "password": storedHash},
          );
          Navigator.of(context).pop(); // Dismiss loading
          final result = response.body.trim();
          if (result == 'success') {
            await user_secureStorage.write(
                key: 'username', value: widget.username);
            await user_secureStorage.write(
                key: 'password_hash', value: storedHash);
            await user_secureStorage.write(
                key: 'user_logged_in', value: "True");

            showLoadingDialog();
            final checker = UserChecker();
            final passed = await checker.performChecks(widget.username);

            if (passed) {
              Navigator.of(context).pop(); // Dismiss loading
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => WelcomePage(username: widget.username),
                ),
              );
            } else {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => NewUserPage(username: widget.username),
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
      } else {
        // OFFLINE LOGIN
        Navigator.of(context).pop(); // Dismiss loading
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => WelcomePage(username: widget.username),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        showDialogBox("Error", e.toString());
      }
    }
  }

  Future<void> _authenticateWithBiometrics() async {
    try {
      final isAvailable = await _localAuth.canCheckBiometrics;
      final isDeviceSupported = await _localAuth.isDeviceSupported();

      if (!isAvailable || !isDeviceSupported) {
        showDialogBox("Biometrics Not Available",
            "Biometric authentication is not available on this device.");
        return;
      }

      final authenticated = await _localAuth.authenticate(
        localizedReason: 'Authenticate to login as ${widget.username}',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );

      if (authenticated) {
        await _proceedWithBiometricLogin();
      }
    } catch (e) {
      showDialogBox("Biometric Error", e.toString());
    }
  }

  @override
  void dispose() {
    _statusSubscription.cancel();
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
    final password = passwordController.text.trim();

    if (password.isEmpty) {
      showDialogBox("Error", "Please enter your password");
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
          body: {"username": widget.username, "password": hashedPassword},
        );
        Navigator.of(context).pop(); // Dismiss loading
        final result = response.body.trim();
        if (result == 'success') {
          await user_secureStorage.write(
              key: 'username', value: widget.username);
          await user_secureStorage.write(
              key: 'password_hash', value: hashedPassword);
          await user_secureStorage.write(key: 'user_logged_in', value: "True");
          // Store for offline login
          passwordController.clear();
          showLoadingDialog();
          final checker = UserChecker();
          final passed = await checker.performChecks(widget.username);

          if (passed) {
            Navigator.of(context).pop(); // Dismiss loading
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => WelcomePage(username: widget.username),
              ),
            );
          } else {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => NewUserPage(username: widget.username),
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
        final storedHash = await user_secureStorage.read(key: 'password_hash');

        Navigator.of(context).pop(); // Dismiss loading

        if (hashedPassword == storedHash) {
          passwordController.clear();
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => WelcomePage(username: widget.username),
            ),
          );
        } else {
          showDialogBox(
              "Offline Login Failed", "Invalid password (offline mode)");
        }
      } catch (e) {
        Navigator.of(context).pop();
        showDialogBox("Offline Login Error", e.toString());
      }
    } else {
      showDialogBox("Please wait...", "Checking connection status.");
    }
  }

  Future<void> goToFullLogin() async {
    // Clear all secure storage keys
    await user_secureStorage.delete(key: 'username');
    await user_secureStorage.delete(key: 'password_hash');
    await user_secureStorage.delete(key: 'user_logged_in');
    await user_secureStorage.delete(key: 'balance');
    await user_secureStorage.delete(key: 'as_of');
    await user_secureStorage.delete(key: 'name');
    await user_secureStorage.delete(key: 'device_id');
    await user_secureStorage.delete(key: 'public_key');
    await user_secureStorage.delete(key: 'public_key_created_at');
    await user_secureStorage.delete(key: 'biometrics_enabled');

    // Set user_logged_in to false
    await user_secureStorage.write(key: 'user_logged_in', value: "False");

    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginPage(),
        ),
      );
    }
  }

  void showLoadingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(),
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
                    const SizedBox(height: 40),
                    // Welcome message
                    Text(
                      "Welcome Back!",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.nunito(
                        color: kPrimary,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Profile photo
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: kPrimary.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: CircleAvatar(
                        radius: 60,
                        backgroundColor: Colors.white,
                        backgroundImage: widget.profilePhotoBytes != null
                            ? MemoryImage(widget.profilePhotoBytes!)
                            : null,
                        child: widget.profilePhotoBytes == null
                            ? Icon(
                                Icons.person_2_rounded,
                                size: 60,
                                color: kPrimary,
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Username display
                    Text(
                      widget.username.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.nunito(
                        color: kText,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 40),
                    // Login Card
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
                            Text(
                              "Enter Password",
                              textAlign: TextAlign.center,
                              style: GoogleFonts.nunito(
                                color: kPrimary,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 20),
                            // Password Field
                            TextField(
                              controller: passwordController,
                              obscureText: _obscurePassword,
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white,
                                hintText: "Password",
                                prefixIcon: Icon(Icons.lock_outline_rounded,
                                    color: kPrimary),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    color: kPrimary,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                                ),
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
                              onSubmitted: (_) => login(),
                            ),
                            const SizedBox(height: 20),
                            // Biometric Login Button (if enabled)
                            if (_biometricsEnabled && !_isCheckingBiometrics)
                              Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: kPrimary.withOpacity(0.2),
                                      blurRadius: 8,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 18),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      side: BorderSide(
                                        color: kPrimary,
                                        width: 2,
                                      ),
                                    ),
                                    elevation: 0,
                                  ),
                                  onPressed: _authenticateWithBiometrics,
                                  icon: Icon(
                                    Icons.fingerprint,
                                    color: kPrimary,
                                    size: 28,
                                  ),
                                  label: Text(
                                    "Login with Biometrics",
                                    style: GoogleFonts.nunito(
                                      fontSize: 15,
                                      color: kPrimary,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ),
                            if (_biometricsEnabled && !_isCheckingBiometrics)
                              Row(
                                children: [
                                  Expanded(
                                    child: Divider(
                                      color: kText.withOpacity(0.2),
                                    ),
                                  ),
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
                                    child: Divider(
                                      color: kText.withOpacity(0.2),
                                    ),
                                  ),
                                ],
                              ),
                            if (_biometricsEnabled && !_isCheckingBiometrics)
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
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 18),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  elevation: 0,
                                ),
                                onPressed: login,
                                child: Text(
                                  "Login",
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
                            // Use different account link
                            TextButton(
                              onPressed: goToFullLogin,
                              child: Text(
                                "Not you? Use a different account",
                                style: GoogleFonts.nunito(
                                  fontSize: 14,
                                  color: kPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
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
