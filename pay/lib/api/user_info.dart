import 'dart:convert';
import 'package:http/http.dart' as http;

class UserInfoApi {
  static const _endpoint =
      'https://api.nonetpay.example.com/nonet/user_check.php';

  static Future<Map<String, dynamic>> fetchAccountDetails(
      String username) async {
    final response = await http.post(
      Uri.parse(_endpoint),
      body: {'username': username},
    );

    final data = jsonDecode(response.body);

    if (response.statusCode == 200 && data['status'] == 'success') {
      return data as Map<String, dynamic>;
    }

    throw Exception(data['error'] ?? 'Unable to fetch account details');
  }
}

