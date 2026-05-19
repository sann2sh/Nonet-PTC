import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

class VersionChecker {
  static const String versionApiUrl =
      'https://api.nonetpay.example.com/nonet/get_app_version.php';

  static PackageInfo? _packageInfo;
  static bool _initialized = false;

  // Initialize package info (call this once)
  static Future<void> initialize() async {
    if (!_initialized) {
      _packageInfo = await PackageInfo.fromPlatform();
      _initialized = true;
    }
  }

  // Get current app version from package info
  static String getCurrentVersion() {
    if (_packageInfo == null) {
      // Fallback if not initialized
      return '1.0.0';
    }
    return _packageInfo!.version; // Returns version without build number
  }

  static int getCurrentBuildNumber() {
    if (_packageInfo == null) {
      // Fallback if not initialized
      return 1;
    }
    // Build number is in versionCode (Android) or buildNumber (iOS)
    return int.tryParse(_packageInfo!.buildNumber) ?? 1;
  }

  // Compare version strings (e.g., "1.0.0" vs "1.0.1")
  static int compareVersions(String version1, String version2) {
    final v1Parts = version1.split('.').map(int.parse).toList();
    final v2Parts = version2.split('.').map(int.parse).toList();

    // Pad shorter version with zeros
    while (v1Parts.length < v2Parts.length) v1Parts.add(0);
    while (v2Parts.length < v1Parts.length) v2Parts.add(0);

    for (int i = 0; i < v1Parts.length; i++) {
      if (v1Parts[i] < v2Parts[i]) return -1;
      if (v1Parts[i] > v2Parts[i]) return 1;
    }
    return 0;
  }

  // Fetch latest version from server
  static Future<Map<String, dynamic>?> fetchLatestVersion() async {
    try {
      final response = await http.get(Uri.parse(versionApiUrl));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'success') {
          return {
            'latest_version': data['latest_version'],
            'build_number': data['build_number'],
            'update_url': data['update_url'],
            'force_update': data['force_update'] ?? true,
            'message': data['message'] ?? 'A new version is available.',
          };
        }
      }
    } catch (e) {
      print('Error fetching version: $e');
      return null;
    }
    return null;
  }

  // Check if update is required
  static Future<bool> isUpdateRequired() async {
    // Ensure package info is initialized
    if (!_initialized) {
      await initialize();
    }

    final latestVersionInfo = await fetchLatestVersion();
    if (latestVersionInfo == null) {
      // If we can't fetch version, allow app to continue (optional: return true to block)
      return false;
    }

    final currentVersion = getCurrentVersion();
    final latestVersion = latestVersionInfo['latest_version'] as String;
    final currentBuild = getCurrentBuildNumber();
    final latestBuild = latestVersionInfo['build_number'] as int;
    final forceUpdate = latestVersionInfo['force_update'] as bool;

    // Check version first
    final versionComparison = compareVersions(currentVersion, latestVersion);
    if (versionComparison < 0) {
      // Current version is older
      return forceUpdate;
    } else if (versionComparison == 0) {
      // Same version, check build number
      if (currentBuild < latestBuild) {
        return forceUpdate;
      }
    }

    // Current version is up to date or newer
    return false;
  }

  // Get version info for display
  static Future<Map<String, dynamic>?> getVersionInfo() async {
    return await fetchLatestVersion();
  }

  // Launch update URL
  static Future<bool> launchUpdateUrl(String url,
      {BuildContext? context}) async {
    try {
      // Ensure URL has proper scheme
      String formattedUrl = url.trim();
      if (!formattedUrl.startsWith('http://') &&
          !formattedUrl.startsWith('https://')) {
        formattedUrl = 'https://$formattedUrl';
      }

      final uri = Uri.parse(formattedUrl);

      // Try to launch with external application first (opens in browser)
      try {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (launched) {
          return true;
        }
      } catch (e) {
        print('Failed to launch with externalApplication: $e');
      }

      // Fallback: try platform default
      try {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.platformDefault,
        );
        if (launched) {
          return true;
        }
      } catch (e) {
        print('Failed to launch with platformDefault: $e');
      }

      // Last resort: try external non-browser
      try {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalNonBrowserApplication,
        );
        if (launched) {
          return true;
        }
      } catch (e) {
        print('Failed to launch with externalNonBrowserApplication: $e');
      }

      // If all methods fail, show error message
      if (context != null) {
        _showUrlErrorDialog(context, formattedUrl);
      }
      return false;
    } catch (e) {
      print('Error launching URL: $e');
      if (context != null) {
        _showUrlErrorDialog(context, url);
      }
      return false;
    }
  }

  // Show error dialog if URL can't be opened
  static void _showUrlErrorDialog(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unable to Open Link'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Please copy this link and open it in your browser:'),
            const SizedBox(height: 12),
            SelectableText(
              url,
              style: const TextStyle(
                color: Colors.blue,
                decoration: TextDecoration.underline,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: url));
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Link copied to clipboard')),
              );
            },
            child: const Text('Copy Link'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // Show update dialog (blocks app usage)
  static Future<void> showUpdateDialog(
      BuildContext context, Map<String, dynamic> versionInfo) async {
    final updateUrl = versionInfo['update_url'] as String;
    final message = versionInfo['message'] as String;

    return showDialog(
      context: context,
      barrierDismissible: false, // Prevent dismissing by tapping outside
      builder: (BuildContext context) {
        return WillPopScope(
          onWillPop: () async => false, // Prevent back button from closing
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(Icons.system_update,
                    color: const Color.fromARGB(255, 48, 63, 159), size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Update Required',
                    style: GoogleFonts.nunito(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: const Color.fromARGB(255, 48, 63, 159),
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: GoogleFonts.nunito(
                    fontSize: 16,
                    color: Colors.grey[800],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color.fromARGB(255, 48, 63, 159),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: const Color.fromARGB(255, 48, 63, 159)!),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline,
                          color: const Color.fromARGB(255, 48, 63, 159),
                          size: 20),
                      const SizedBox(width: 8),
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
              ],
            ),
            actions: [
              ElevatedButton.icon(
                onPressed: () async {
                  await launchUpdateUrl(updateUrl, context: context);
                },
                icon: const Icon(Icons.download, color: Colors.white),
                label: Text(
                  'Update Now',
                  style: GoogleFonts.nunito(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color.fromARGB(255, 48, 63, 159),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
