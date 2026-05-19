import 'dart:convert';
import 'package:http/http.dart' as http;
import '/secure_storage/secure_storage.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:cryptography/cryptography.dart';

const String apiUrl =
    "https://api.nonetpay.example.com/nonet/user_check.php"; // Edit to your endpoint

class UserChecker {
  Future<String?> getDeviceId() async {
    final info = DeviceInfoPlugin();
    final android = await info.androidInfo;
    return android.id;
  }

  Future<bool> performChecks(String username) async {
    final String updateUrl =
        'https://api.nonetpay.example.com/nonet/update_user.php';
    try {
      final response = await http.post(
        Uri.parse(apiUrl),
        body: {
          'username': username,
        },
      );
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        print('UserChecker response: $data'); // Debug log
        
        if (data['status'] == 'success') {
          // Use null-safe access to prevent type errors
          String? deviceId = data['device_id']?.toString();
          String? publicKey = data['public_key']?.toString();
          String balance = data['balance']?.toString() ?? '0.00';
          String name = data['name']?.toString() ?? username;
          String? publicKeyCreatedAt = data['public_key_created_at']?.toString();

          // Save balance and creation date
          await user_secureStorage.write(key: 'balance', value: balance);
          await user_secureStorage.write(key: 'name', value: name);
          if (publicKeyCreatedAt != null) {
            await user_secureStorage.write(
                key: 'public_key_created_at', value: publicKeyCreatedAt);
          }

          String? local_public_key =
              await user_secureStorage.read(key: 'public_key');
          String? local_deviceId = await getDeviceId();

          // Check if we need to generate new keys
          // Keys need regeneration if:
          // 1. Server has no public key for this user (publicKey is null or empty), OR
          // 2. Local public key doesn't match server, OR
          // 3. Device ID doesn't match
          bool needsKeyRegeneration = 
              (publicKey == null || publicKey.isEmpty) ||
              (publicKey != local_public_key) ||
              (deviceId != local_deviceId);

          if (needsKeyRegeneration) {
            print('UserChecker: Regenerating keys...'); // Debug log
            final algorithm = Ed25519();
            final keyPair = await algorithm.newKeyPair();
            final newPublicKey = await keyPair.extractPublicKey();
            final privateKeyBytes = await keyPair.extractPrivateKeyBytes();

            String generatedPublicKey = base64Encode(newPublicKey.bytes);
            String generatedPrivateKey = base64Encode(privateKeyBytes);

            // Send to server
            final updateResponse = await http.post(
              Uri.parse(updateUrl),
              body: {
                'username': username,
                'device_id': local_deviceId,
                'public_key': generatedPublicKey,
              },
            );

            // Validate server response
            if (updateResponse.statusCode == 200) {
              final updateData = jsonDecode(updateResponse.body);

              if (updateData['status'] == 'success') {
                // Save everything on success
                await user_secureStorage.write(key: 'username', value: username);
                await user_secureStorage.write(key: 'device_id', value: local_deviceId ?? '');
                await user_secureStorage.write(key: 'private_key', value: generatedPrivateKey);
                await user_secureStorage.write(key: 'public_key', value: generatedPublicKey);
                await user_secureStorage.write(key: 'name', value: name);
                await user_secureStorage.write(key: 'balance', value: balance);
                print('UserChecker: Keys regenerated and saved successfully'); // Debug log
              } else {
                print('UserChecker: Update failed - ${updateData['message']}'); // Debug log
              }
            }
          } else {
            // Keys match, just save the user data locally
            await user_secureStorage.write(key: 'username', value: username);
            await user_secureStorage.write(key: 'name', value: name);
            print('UserChecker: User data synced, keys unchanged'); // Debug log
          }

          return true; // User exists on server
          
        } else if (data['status'] == 'no user') {
          // User truly doesn't exist in user_info table - this is a new user
          print('UserChecker: User not found in user_info - new user'); // Debug log
          return false;
        } else {
          // Unexpected status (could be an error)
          print('UserChecker: Unexpected status - ${data['status']}'); // Debug log
          // Treat as error, NOT as "new user" - return true to prevent registration redirect
          // The app might not work fully, but at least won't force registration
          return true; // Conservative: don't redirect to registration on unknown error
        }
      } else {
        // Server error (non-200 status)
        print('UserChecker: Server error - ${response.statusCode}'); // Debug log
        return true; // Conservative: don't redirect to registration on server error
      }
    } catch (e) {
      // Network error or JSON error
      print('UserChecker error: $e');
      // IMPORTANT: On error, don't assume user is new!
      // Return true to prevent incorrect registration redirect.
      // The app will proceed to WelcomePage, which might have limited functionality.
      return true;
    }
  }
}
