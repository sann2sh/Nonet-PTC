// transactions_api.dart

import 'dart:convert';
import 'package:http/http.dart' as http;

class TransactionsApi {
  // Returns a List of transactions, throws on error
  static Future<List<Map<String, dynamic>>> fetchRecentTransactions(
      String username) async {
    final url =
        'https://api.nonetpay.example.com/nonet/get_transactions.php';
    final response = await http.post(
      Uri.parse(url),
      body: {'username': username},
    );
    final data = jsonDecode(response.body);
    if (response.statusCode == 200) {
      if (data['status'] == 'success' && data['transactions'] != null) {
        List<Map<String, dynamic>> transactions;
        // If transactions is a List, convert it
        if (data['transactions'] is List) {
          transactions = List<Map<String, dynamic>>.from(data['transactions']);
        } else {
          // If it's a single transaction, wrap it in a list
          transactions = [data['transactions'] as Map<String, dynamic>];
        }
        
        // Client-side filtering: ONLY return transactions where username matches
        // This ensures we never show transactions where user is in secondparty
        final filteredTransactions = transactions.where((transaction) {
          final transactionUsername = transaction['username']?.toString().toLowerCase().trim() ?? '';
          final currentUsername = username.toLowerCase().trim();
          return transactionUsername == currentUsername;
        }).toList();
        
        return filteredTransactions;
      } else if (data['transactions'] == null ||
          (data['transactions'] is List &&
              (data['transactions'] as List).isEmpty)) {
        // No transactions found, return empty list
        return [];
      } else {
        throw data['error'] ?? 'Unknown error';
      }
    } else {
      throw data['error'] ?? 'Failed to fetch transactions';
    }
  }

  // Returns all transactions for statement page
  static Future<List<Map<String, dynamic>>> fetchAllTransactions(
      String username) async {
    final url =
        'https://api.nonetpay.example.com/nonet/get_transactions.php';
    final response = await http.post(
      Uri.parse(url),
      body: {'username': username, 'limit': '10000'}, // High limit to get all transactions
    );
    final data = jsonDecode(response.body);
    if (response.statusCode == 200) {
      if (data['status'] == 'success' && data['transactions'] != null) {
        List<Map<String, dynamic>> transactions;
        // If transactions is a List, convert it
        if (data['transactions'] is List) {
          transactions = List<Map<String, dynamic>>.from(data['transactions']);
        } else {
          // If it's a single transaction, wrap it in a list
          transactions = [data['transactions'] as Map<String, dynamic>];
        }
        
        // Client-side filtering: ONLY return transactions where username matches
        // This ensures we never show transactions where user is in secondparty
        final filteredTransactions = transactions.where((transaction) {
          final transactionUsername = transaction['username']?.toString().toLowerCase().trim() ?? '';
          final currentUsername = username.toLowerCase().trim();
          return transactionUsername == currentUsername;
        }).toList();
        
        return filteredTransactions;
      } else if (data['transactions'] == null ||
          (data['transactions'] is List &&
              (data['transactions'] as List).isEmpty)) {
        // No transactions found, return empty list
        return [];
      } else {
        throw data['error'] ?? 'Unknown error';
      }
    } else {
      throw data['error'] ?? 'Failed to fetch transactions';
    }
  }
}
