import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter/services.dart';

import '/api/profile_photo.dart';
import '/api/user_info.dart';
import '/helpers/connection_status.dart';
import '/secure_storage/secure_storage.dart';
import 'dollarsign_background.dart';
import '/auth/login.dart';

const String API_URL = "https://api.nonetpay.example.com/nonet/";

class AccountDetailsPage extends StatefulWidget {
  final String username;

  const AccountDetailsPage({super.key, required this.username});

  @override
  State<AccountDetailsPage> createState() => _AccountDetailsPageState();
}

class _AccountDetailsPageState extends State<AccountDetailsPage> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _details;
  Uint8List? _photoBytes;
  bool _isUploadingPhoto = false;
  String? _uploadError;
  bool _isOffline = false;
  final ImagePicker _imagePicker = ImagePicker();
  final LocalAuthentication _localAuth = LocalAuthentication();
  bool _biometricsEnabled = false;
  bool _isCheckingBiometrics = true;

  @override
  void initState() {
    super.initState();
    _isOffline = !ConnectionStatus().isOnline;
    _loadLocalPhotoFromDisk();
    _loadDetails();
    _checkBiometricsStatus();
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

  Future<void> _toggleBiometrics() async {
    if (_biometricsEnabled) {
      // Disable biometrics
      await user_secureStorage.write(key: 'biometrics_enabled', value: "False");
      setState(() {
        _biometricsEnabled = false;
      });
    } else {
      // Enable biometrics - verify password from server first
      String? password;
      final scaffoldContext = context; // Store widget context

      // Show password input dialog
      final passwordVerified = await showDialog<bool>(
        context: scaffoldContext,
        barrierDismissible: false,
        builder: (dialogContext) {
          final passwordController = TextEditingController();
          bool obscurePassword = true;
          bool isDisposed = false;

          void disposeController() {
            if (!isDisposed) {
              isDisposed = true;
              passwordController.dispose();
            }
          }

          return StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: Text(
                'Verify Password',
                style: GoogleFonts.nunito(
                  fontWeight: FontWeight.bold,
                  color: const Color.fromARGB(255, 48, 63, 159),
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Enter your account password to enable biometric login',
                      style: GoogleFonts.nunito(),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: passwordController,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        hintText: 'Enter your password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () {
                            setDialogState(() {
                              obscurePassword = !obscurePassword;
                            });
                          },
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onSubmitted: (_) async {
                        password = passwordController.text.trim();
                        Navigator.of(dialogContext).pop(true);
                        await Future.delayed(const Duration(milliseconds: 100));
                        disposeController();
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    Navigator.of(dialogContext).pop(false);
                    await Future.delayed(const Duration(milliseconds: 100));
                    disposeController();
                  },
                  child: Text(
                    'Cancel',
                    style: GoogleFonts.nunito(
                      color: Colors.grey[600],
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    password = passwordController.text.trim();
                    Navigator.of(dialogContext).pop(true);
                    await Future.delayed(const Duration(milliseconds: 100));
                    disposeController();
                  },
                  child: Text(
                    'Verify',
                    style: GoogleFonts.nunito(
                      color: const Color.fromARGB(255, 48, 63, 159),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );

      if (passwordVerified != true || password == null || password!.isEmpty) {
        return;
      }

      if (!mounted) return;

      // Wait for dialog to fully close using post frame callback
      await WidgetsBinding.instance.endOfFrame;
      await Future.delayed(const Duration(milliseconds: 200));

      // Verify password with server
      if (!mounted) return;

      try {
        // Check if online
        final isOnline = ConnectionStatus().isOnline;
        if (!isOnline) {
          if (mounted) {
            await Future.delayed(const Duration(milliseconds: 100));
            if (mounted) {
              await showDialog(
                context: scaffoldContext,
                builder: (context) => AlertDialog(
                  title: Text(
                    'No Internet',
                    style: GoogleFonts.nunito(
                      fontWeight: FontWeight.bold,
                      color: const Color.fromARGB(255, 48, 63, 159),
                    ),
                  ),
                  content: Text(
                    'Internet connection required to verify password.',
                    style: GoogleFonts.nunito(),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'OK',
                        style: GoogleFonts.nunito(
                          color: const Color.fromARGB(255, 48, 63, 159),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
          }
          return;
        }

        if (!mounted) return;

        // Show loading - wait a bit more to ensure previous dialog is fully closed
        await Future.delayed(const Duration(milliseconds: 100));

        if (!mounted) return;

        showDialog(
          context: scaffoldContext,
          barrierDismissible: false,
          builder: (_) => const Center(child: CircularProgressIndicator()),
        );

        // Hash password
        final hashedPassword =
            sha256.convert(utf8.encode(password!)).toString();

        // Verify with server
        final response = await http.post(
          Uri.parse('${API_URL}login.php'),
          body: {
            "username": widget.username,
            "password": hashedPassword,
          },
        );

        if (mounted) {
          Navigator.of(scaffoldContext).pop(); // Dismiss loading
        }

        if (!mounted) return;

        final result = response.body.trim();

        if (result != 'success') {
          if (mounted) {
            await Future.delayed(const Duration(milliseconds: 100));
            if (mounted) {
              await showDialog(
                context: scaffoldContext,
                builder: (context) => AlertDialog(
                  title: Text(
                    'Verification Failed',
                    style: GoogleFonts.nunito(
                      fontWeight: FontWeight.bold,
                      color: Colors.red[700],
                    ),
                  ),
                  content: Text(
                    'Invalid password. Please try again.',
                    style: GoogleFonts.nunito(),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'OK',
                        style: GoogleFonts.nunito(
                          color: const Color.fromARGB(255, 48, 63, 159),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
          }
          return;
        }

        if (!mounted) return;

        // Password verified - now check biometrics availability
        final isAvailable = await _localAuth.canCheckBiometrics;
        final isDeviceSupported = await _localAuth.isDeviceSupported();

        if (!isAvailable || !isDeviceSupported) {
          if (mounted) {
            await Future.delayed(const Duration(milliseconds: 100));
            if (mounted) {
              await showDialog(
                context: scaffoldContext,
                builder: (context) => AlertDialog(
                  title: Text(
                    'Biometrics Not Available',
                    style: GoogleFonts.nunito(
                      fontWeight: FontWeight.bold,
                      color: const Color.fromARGB(255, 48, 63, 159),
                    ),
                  ),
                  content: Text(
                    'Biometric authentication is not available on this device.',
                    style: GoogleFonts.nunito(),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'OK',
                        style: GoogleFonts.nunito(
                          color: const Color.fromARGB(255, 48, 63, 159),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
          }
          return;
        }

        if (!mounted) return;

        // Authenticate with biometrics
        final authenticated = await _localAuth.authenticate(
          localizedReason:
              'Authenticate to enable biometric login for ${widget.username}',
          options: const AuthenticationOptions(
            biometricOnly: true,
            stickyAuth: true,
          ),
        );

        if (authenticated) {
          await user_secureStorage.write(
              key: 'biometrics_enabled', value: "True");
          setState(() {
            _biometricsEnabled = true;
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Biometric login enabled',
                  style: GoogleFonts.nunito(),
                ),
                backgroundColor: Colors.green[600],
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          // Try to dismiss loading dialog if it exists
          try {
            Navigator.of(scaffoldContext).pop();
          } catch (_) {
            // Dialog might already be closed, ignore
          }

          // Wait for frame to complete before showing error dialog
          await WidgetsBinding.instance.endOfFrame;
          await Future.delayed(const Duration(milliseconds: 100));

          if (mounted) {
            await showDialog(
              context: scaffoldContext,
              builder: (context) => AlertDialog(
                title: Text(
                  'Error',
                  style: GoogleFonts.nunito(
                    fontWeight: FontWeight.bold,
                    color: const Color.fromARGB(255, 48, 63, 159),
                  ),
                ),
                content: Text(
                  'Failed to verify password: ${e.toString()}',
                  style: GoogleFonts.nunito(),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'OK',
                      style: GoogleFonts.nunito(
                        color: const Color.fromARGB(255, 48, 63, 159),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }
        }
      }
    }
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final isOnline = ConnectionStatus().isOnline;
    setState(() => _isOffline = !isOnline);

    if (!isOnline) {
      // Load from secure storage when offline
      await _loadCachedDetails();
      return;
    }

    try {
      final data = await UserInfoApi.fetchAccountDetails(widget.username);
      setState(() => _details = data);

      // Cache account details to secure storage
      if (data['username'] != null) {
        await user_secureStorage.write(
            key: 'username', value: data['username'].toString());
      }
      if (data['name'] != null) {
        await user_secureStorage.write(
            key: 'name', value: data['name'].toString());
      }
      if (data['device_id'] != null) {
        await user_secureStorage.write(
            key: 'device_id', value: data['device_id'].toString());
      }
      if (data['public_key'] != null) {
        await user_secureStorage.write(
            key: 'public_key', value: data['public_key'].toString());
      }
      if (data['public_key_created_at'] != null) {
        await user_secureStorage.write(
            key: 'public_key_created_at',
            value: data['public_key_created_at'].toString());
      }
      if (data['balance'] != null) {
        await user_secureStorage.write(
            key: 'balance', value: data['balance'].toString());
      }

      final remoteUrl = data['profile_image_url']?.toString();
      if (remoteUrl != null && remoteUrl.isNotEmpty) {
        await _cachePhotoFromUrl(remoteUrl);
      } else {
        // No profile photo in database, delete local cache and show default icon
        await _deleteLocalPhotoCache();
        if (mounted) {
          setState(() => _photoBytes = null);
        }
      }
    } catch (e) {
      // If online fetch fails, try loading cached data
      await _loadCachedDetails();
      if (_details == null) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadCachedDetails() async {
    try {
      final username = await user_secureStorage.read(key: 'username');
      final name = await user_secureStorage.read(key: 'name');
      final deviceId = await user_secureStorage.read(key: 'device_id');
      final publicKey = await user_secureStorage.read(key: 'public_key');
      final balance = await user_secureStorage.read(key: 'balance');
      final publicKeyCreatedAt =
          await user_secureStorage.read(key: 'public_key_created_at');

      if (username != null) {
        setState(() {
          _details = {
            'username': username,
            'name': name ?? 'Not available',
            'device_id': deviceId ?? 'Not available',
            'public_key': publicKey ?? 'Not available',
            'public_key_created_at': publicKeyCreatedAt ?? 'Not available',
            'balance': balance ?? '0',
          };
        });
      } else {
        setState(() {
          _error = 'No cached account details found';
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Failed to load cached details: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          'Account Details',
          style: GoogleFonts.nunito(
            fontWeight: FontWeight.w700,
            color: const Color.fromARGB(255, 48, 63, 159),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      backgroundColor: const Color.fromARGB(255, 206, 214, 223),
      body: Stack(
        children: [
          // Decorative background elements
          Positioned(
            top: -100,
            left: -100,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color.fromARGB(255, 48, 63, 159).withOpacity(0.08),
              ),
            ),
          ),
          Positioned(
            top: 100,
            right: -80,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color.fromARGB(255, 90, 202, 249).withOpacity(0.1),
              ),
            ),
          ),
          Positioned(
            bottom: -120,
            left: -120,
            child: Container(
              width: 350,
              height: 350,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color:
                    const Color.fromARGB(255, 144, 202, 249).withOpacity(0.08),
              ),
            ),
          ),
          // Subtle dollar sign background
          const DollarScribbleBackground(),
          // Main content
          RefreshIndicator(
            color: const Color.fromARGB(255, 48, 63, 159),
            onRefresh: _loadDetails,
            child: ListView(
              padding:
                  const EdgeInsets.fromLTRB(16, kToolbarHeight + 16, 16, 16),
              children: [
                if (_details != null || _isLoading)
                  _ProfileHeader(
                    isUploading: _isUploadingPhoto,
                    photoBytes: _photoBytes,
                    onEdit: _pickAndUploadPhoto,
                    errorText: _uploadError,
                  ),
                if (_isLoading)
                  const SizedBox(
                    height: 200,
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null && !_isOffline)
                  _ErrorState(
                    message: _error!,
                    onRetry: _loadDetails,
                  )
                else if (_details != null)
                  Column(
                    children: [
                      if (_isOffline)
                        Card(
                          color: Colors.orange[50],
                          margin: const EdgeInsets.only(bottom: 16),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Icon(Icons.wifi_off,
                                    color: Colors.orange[700], size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Showing cached account details (offline mode)',
                                    style: GoogleFonts.nunito(
                                      fontSize: 12,
                                      color: Colors.orange[700],
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      _DetailsContent(
                        details: _details!,
                        biometricsEnabled: _biometricsEnabled,
                        isCheckingBiometrics: _isCheckingBiometrics,
                        onToggleBiometrics: _toggleBiometrics,
                      ),
                      const SizedBox(height: 20),
                      // Sign Out Button
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: const Color.fromARGB(255, 7, 2, 1)
                                  .withOpacity(0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                const Color.fromARGB(255, 48, 63, 159),
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 0,
                          ),
                          onPressed: _handleSignOut,
                          icon: const Icon(
                            Icons.logout,
                            color: Colors.white,
                            size: 24,
                          ),
                          label: Text(
                            'Sign Out',
                            style: GoogleFonts.nunito(
                              fontSize: 16,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadLocalPhotoFromDisk() async {
    final file = await _getProfilePhotoFile();
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      setState(() => _photoBytes = bytes);
    }
  }

  Future<File> _getProfilePhotoFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/profile_${widget.username}.jpg');
  }

  Future<void> _deleteLocalPhotoCache() async {
    try {
      final file = await _getProfilePhotoFile();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore deletion errors silently
    }
  }

  Future<void> _cachePhotoFromUrl(String url) async {
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final file = await _getProfilePhotoFile();
        final bytes = response.bodyBytes;
        await file.writeAsBytes(bytes);
        if (mounted) {
          setState(() => _photoBytes = bytes);
        }
      }
    } catch (_) {
      // Ignore caching errors silently
    }
  }

  Future<void> _pickAndUploadPhoto() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      setState(() {
        _isUploadingPhoto = true;
        _uploadError = null;
      });

      final imageUrl = await ProfilePhotoApi.uploadProfilePhoto(
        username: widget.username,
        imageData: base64Encode(bytes),
      );

      final file = await _getProfilePhotoFile();
      await file.writeAsBytes(bytes);
      if (mounted) {
        setState(() {
          _photoBytes = bytes;
          _isUploadingPhoto = false;
          _details = {
            ...?_details,
            'profile_image_url': imageUrl,
          };
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploadingPhoto = false;
          _uploadError = e.toString();
        });
      }
    }
  }

  Future<void> _handleSignOut() async {
    // Show confirmation dialog with options
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Sign Out',
          style: GoogleFonts.nunito(
            fontWeight: FontWeight.bold,
            color: const Color.fromARGB(255, 48, 63, 159),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to sign out?',
              style: GoogleFonts.nunito(
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.orange[200]!,
                  width: 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Colors.orange[700],
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Signing out will clear all saved credentials and biometrics.',
                      style: GoogleFonts.nunito(
                        fontSize: 13,
                        color: Colors.orange[900],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'You can exit the app instead to keep your data saved.',
              style: GoogleFonts.nunito(
                fontSize: 14,
                color: Colors.grey[700],
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop('cancel'),
            child: Text(
              'Cancel',
              style: GoogleFonts.nunito(
                color: Colors.grey[600],
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('exit'),
            child: Text(
              'Exit App',
              style: GoogleFonts.nunito(
                color: const Color.fromARGB(255, 48, 63, 159),
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('signout'),
            child: Text(
              'Sign Out',
              style: GoogleFonts.nunito(
                color: Colors.red[700],
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (action == 'exit') {
      // Fully terminate the app from background processes
      exit(0);
    }

    if (action == 'signout') {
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

      // Navigate to login page and clear navigation stack
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      }
    }
  }
}

class _DetailsContent extends StatelessWidget {
  final Map<String, dynamic> details;
  final bool biometricsEnabled;
  final bool isCheckingBiometrics;
  final VoidCallback onToggleBiometrics;

  const _DetailsContent({
    required this.details,
    required this.biometricsEnabled,
    required this.isCheckingBiometrics,
    required this.onToggleBiometrics,
  });

  @override
  Widget build(BuildContext context) {
    final fields = <_DetailItem>[
      _DetailItem('Username', details['username']),
      _DetailItem('Name', details['name']),
      _DetailItem('Device ID', details['device_id']),
      _DetailItem('Keys Generated on', details['public_key_created_at']),
      _DetailItem('Account Balance', details['balance']),
    ];

    return Column(
      children: [
        ...fields.map(
          (item) => Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            color: const Color.fromARGB(255, 210, 221, 238),
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              title: Text(
                item.label,
                style: GoogleFonts.nunito(
                  fontSize: 14,
                  color: Colors.grey[700],
                ),
              ),
              subtitle: Text(
                item.value?.toString().isNotEmpty == true
                    ? item.value.toString()
                    : 'Not available',
                style: GoogleFonts.nunito(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: const Color.fromARGB(255, 48, 63, 159),
                ),
              ),
            ),
          ),
        ),
        // Biometrics Toggle Card
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          color: const Color.fromARGB(255, 210, 221, 238),
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: Icon(
              Icons.fingerprint,
              color: const Color.fromARGB(255, 48, 63, 159),
              size: 28,
            ),
            title: Text(
              'Enable Biometrics',
              style: GoogleFonts.nunito(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: const Color.fromARGB(255, 50, 66, 73),
              ),
            ),
            subtitle: Text(
              biometricsEnabled
                  ? 'Biometric login is enabled'
                  : 'Use fingerprint or face ID to login',
              style: GoogleFonts.nunito(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
            trailing: isCheckingBiometrics
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Switch(
                    value: biometricsEnabled,
                    onChanged: (_) => onToggleBiometrics(),
                    activeColor: const Color.fromARGB(255, 48, 63, 159),
                  ),
          ),
        ),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final Uint8List? photoBytes;
  final bool isUploading;
  final VoidCallback onEdit;
  final String? errorText;

  const _ProfileHeader({
    required this.photoBytes,
    required this.isUploading,
    required this.onEdit,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final imageProvider = photoBytes != null ? MemoryImage(photoBytes!) : null;

    return Column(
      children: [
        Center(
          child: CircleAvatar(
            radius: 105,
            backgroundColor:
                const Color.fromARGB(255, 48, 63, 159).withOpacity(0.15),
            child: CircleAvatar(
              radius: 100,
              backgroundColor: Colors.white,
              backgroundImage: imageProvider,
              child: imageProvider == null
                  ? const Icon(
                      Icons.person_2_rounded,
                      size: 100,
                      color: Color.fromARGB(255, 48, 63, 159),
                    )
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: CircleAvatar(
            radius: 20,
            backgroundColor: const Color.fromARGB(255, 48, 63, 159),
            child: isUploading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: isUploading ? null : onEdit,
                    icon: const Icon(
                      Icons.edit,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Text(
              errorText!,
              style: GoogleFonts.nunito(
                color: Colors.red[600],
                fontSize: 12,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(Icons.error_outline, color: Colors.red[600], size: 72),
        const SizedBox(height: 12),
        Text(
          'Unable to load your account details.',
          style: GoogleFonts.nunito(
            fontSize: 16,
            color: Colors.red[700],
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: GoogleFonts.nunito(
            fontSize: 13,
            color: Colors.red[400],
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: onRetry,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color.fromARGB(255, 48, 63, 159),
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: const Text('Retry'),
        ),
      ],
    );
  }
}

class _DetailItem {
  final String label;
  final dynamic value;

  const _DetailItem(this.label, this.value);
}
