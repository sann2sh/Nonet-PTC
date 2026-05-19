import 'dart:convert';
import 'package:http/http.dart' as http;

class ProfilePhotoApi {
  static const _uploadEndpoint =
      'https://api.nonetpay.example.com/nonet/upload_profile_photo.php';

  /// Uploads the base64 encoded [imageData] and returns the absolute URL
  /// of the stored profile image.
  static Future<String> uploadProfilePhoto({
    required String username,
    required String imageData,
  }) async {
    final response = await http.post(
      Uri.parse(_uploadEndpoint),
      body: {
        'username': username,
        'image_base64': imageData,
      },
    );

    final body = jsonDecode(response.body);

    if (response.statusCode == 200 && body['status'] == 'success') {
      return body['profile_image_url'];
    }

    throw Exception(body['error'] ?? 'Failed to upload profile image');
  }
}

