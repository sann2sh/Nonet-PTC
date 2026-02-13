import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'auth/login.dart';
import 'auth/quick_login.dart';
import 'helpers/connection_status.dart';
import 'helpers/navigation_observer.dart';
import 'helpers/version_checker.dart';
import 'secure_storage/secure_storage.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ConnectionStatus().initialize();
  // Initialize version checker
  await VersionChecker.initialize();
  runApp(const VersionCheckWrapper());
}

// Wrapper to check version before showing app
class VersionCheckWrapper extends StatefulWidget {
  const VersionCheckWrapper({super.key});

  @override
  State<VersionCheckWrapper> createState() => _VersionCheckWrapperState();
}

class _VersionCheckWrapperState extends State<VersionCheckWrapper> {
  bool _isCheckingVersion = true;
  bool _isUpdateRequired = false;
  Map<String, dynamic>? _versionInfo;

  @override
  void initState() {
    super.initState();
    _checkVersion();
  }

  Future<void> _checkVersion() async {
    try {
      final updateRequired = await VersionChecker.isUpdateRequired();
      final versionInfo = await VersionChecker.getVersionInfo();

      if (mounted) {
        setState(() {
          _isCheckingVersion = false;
          _isUpdateRequired = updateRequired;
          _versionInfo = versionInfo;
        });

        // If update is required, show the dialog
        if (_isUpdateRequired && _versionInfo != null) {
          // Wait a bit for the app to initialize, then show dialog
          WidgetsBinding.instance.addPostFrameCallback((_) {
            VersionChecker.showUpdateDialog(context, _versionInfo!);
          });
        }
      }
    } catch (e) {
      // If version check fails, allow app to continue (optional: block it)
      if (mounted) {
        setState(() {
          _isCheckingVersion = false;
          _isUpdateRequired = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // If checking version, show loading screen
    if (_isCheckingVersion) {
      return MaterialApp(
        title: 'Nonet',
        theme: ThemeData(primarySwatch: Colors.blue),
        navigatorObservers: [appRouteObserver],
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  'Checking for updates...',
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // If update required, show blocking screen instead of app
    if (_isUpdateRequired && _versionInfo != null) {
      return MaterialApp(
        title: 'Nonet',
        theme: ThemeData(primarySwatch: Colors.blue),
        navigatorObservers: [appRouteObserver],
        home: UpdateRequiredScreen(versionInfo: _versionInfo!),
      );
    }

    // If no update required, show normal app
    return const AuthApp();
  }
}

// Screen that blocks app usage when update is required
class UpdateRequiredScreen extends StatelessWidget {
  final Map<String, dynamic> versionInfo;

  const UpdateRequiredScreen({super.key, required this.versionInfo});

  @override
  Widget build(BuildContext context) {
    final updateUrl = versionInfo['update_url'] as String;
    final message = versionInfo['message'] as String;

    return WillPopScope(
      onWillPop: () async => false, // Prevent back button
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.system_update,
                  size: 80,
                  color: const Color.fromARGB(255, 48, 63, 159),
                ),
                const SizedBox(height: 24),
                Text(
                  'Update Required',
                  style: GoogleFonts.nunito(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: const Color.fromARGB(255, 48, 63, 159),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  message,
                  style: GoogleFonts.nunito(
                    fontSize: 16,
                    color: const Color.fromARGB(255, 50, 66, 73),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color:
                        const Color.fromARGB(255, 48, 63, 159).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color.fromARGB(255, 48, 63, 159)
                          .withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: const Color.fromARGB(255, 48, 63, 159),
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'You must update the app to continue using it.',
                          style: GoogleFonts.nunito(
                            fontSize: 14,
                            color: const Color.fromARGB(255, 48, 63, 159),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                ElevatedButton.icon(
                  onPressed: () async {
                    await VersionChecker.launchUpdateUrl(updateUrl,
                        context: context);
                  },
                  icon:
                      const Icon(Icons.download, color: Colors.white, size: 24),
                  label: Text(
                    'Update Now',
                    style: GoogleFonts.nunito(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 48, 63, 159),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 32, vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AuthApp extends StatefulWidget {
  const AuthApp({super.key});

  @override
  State<AuthApp> createState() => _AuthAppState();
}

class _AuthAppState extends State<AuthApp> {
  Widget? _initialPage;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _checkSavedLogin();
  }

  Future<void> _checkSavedLogin() async {
    try {
      final userLoggedIn = await user_secureStorage.read(key: 'user_logged_in');
      final username = await user_secureStorage.read(key: 'username');

      if (userLoggedIn == "True" && username != null && username.isNotEmpty) {
        // Load profile photo
        Uint8List? profilePhotoBytes;
        try {
          final dir = await getApplicationDocumentsDirectory();
          final file = File('${dir.path}/profile_$username.jpg');
          if (await file.exists()) {
            profilePhotoBytes = await file.readAsBytes();
          }
        } catch (_) {
          // Ignore photo loading errors
        }

        if (mounted) {
          setState(() {
            _initialPage = QuickLoginPage(
              username: username,
              profilePhotoBytes: profilePhotoBytes,
            );
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _initialPage = const LoginPage();
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      // If check fails, default to login page
      if (mounted) {
        setState(() {
          _initialPage = const LoginPage();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return MaterialApp(
        title: 'Nonet',
        theme: ThemeData(primarySwatch: Colors.blue),
        navigatorObservers: [appRouteObserver],
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  'Loading...',
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return MaterialApp(
      title: 'Nonet',
      theme: ThemeData(primarySwatch: Colors.blue),
      navigatorObservers: [appRouteObserver],
      home: _initialPage ?? const LoginPage(),
    );
  }
}
