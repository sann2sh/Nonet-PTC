import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '/api/transactions.dart';
import '/api/balance.dart';
import '/api/user_info.dart';
import '/helpers/connection_status.dart';
import 'dart:async';

class StatementPage extends StatefulWidget {
  final String username;
  final double? currentBalance;

  const StatementPage({
    super.key,
    required this.username,
    this.currentBalance,
  });

  @override
  State<StatementPage> createState() => _StatementPageState();
}

class _StatementPageState extends State<StatementPage> {
  List<Map<String, dynamic>> _allTransactions = [];
  bool _isLoading = true;
  String? _error;
  double? _currentBalance;
  String? _fullName;
  bool? _isOnline;

  @override
  void initState() {
    super.initState();
    _isOnline = ConnectionStatus().isOnline;
    _loadStatement();
  }

  Future<void> _loadStatement() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Get current balance if not provided
      if (widget.currentBalance == null) {
        try {
          final userData = await UserApi.fetchUserInfo(widget.username);
          _currentBalance = double.tryParse(userData['balance'].toString());
        } catch (e) {
          print('Error fetching balance: $e');
        }
      } else {
        _currentBalance = widget.currentBalance;
      }

      // Fetch full name from user info
      try {
        final userInfo = await UserInfoApi.fetchAccountDetails(widget.username);
        _fullName = userInfo['name']?.toString();
      } catch (e) {
        print('Error fetching user info: $e');
        _fullName = null;
      }

      // Fetch all transactions
      if (_isOnline == true) {
        final transactions =
            await TransactionsApi.fetchAllTransactions(widget.username);
        
        // Calculate running balance for each transaction
        // Transactions come newest first, so we work backwards
        double runningBalance = _currentBalance ?? 0.0;
        List<Map<String, dynamic>> transactionsWithBalance = [];
        
        for (var transaction in transactions) {
          final amount = double.tryParse(transaction['amount']?.toString() ?? '0') ?? 0.0;
          final type = transaction['type']?.toString().toLowerCase() ?? '';
          
          // Store balance after this transaction (current running balance)
          final balanceAfter = runningBalance;
          
          // Calculate balance before this transaction by reversing the effect
          // If it's a debit (sent), we need to add back to get previous balance
          // If it's a credit (received), we need to subtract to get previous balance
          if (type == 'debit') {
            // User sent money, so balance before this transaction was higher
            runningBalance = runningBalance + amount;
          } else if (type == 'credit') {
            // User received money, so balance before this transaction was lower
            runningBalance = runningBalance - amount;
          }
          
          transactionsWithBalance.add({
            ...transaction,
            'balance_after': balanceAfter,
          });
        }
        
        // Keep transactions in descending order (newest first)
        // No need to reverse - transactions already come newest first
        
        setState(() {
          _allTransactions = transactionsWithBalance;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'No Internet Connection';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  String _formatDate(dynamic timestamp) {
    if (timestamp == null) return 'Unknown';

    DateTime dt;
    try {
      if (timestamp is int) {
        dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
      } else if (timestamp is String) {
        final intValue = int.tryParse(timestamp);
        if (intValue != null && intValue > 1000000000) {
          dt = DateTime.fromMillisecondsSinceEpoch(intValue * 1000);
        } else {
          dt = DateTime.parse(timestamp);
        }
      } else if (timestamp is num) {
        dt = DateTime.fromMillisecondsSinceEpoch(timestamp.toInt() * 1000);
      } else {
        return 'Unknown';
      }

      return "${dt.year}-${_two(dt.month)}-${_two(dt.day)} ${_two(dt.hour)}:${_two(dt.minute)}:${_two(dt.second)}";
    } catch (e) {
      return 'Unknown';
    }
  }

  String _two(int x) => x.toString().padLeft(2, '0');

  bool _isSendTransaction(Map<String, dynamic> transaction) {
    final type = transaction['type']?.toString().toLowerCase() ?? '';
    if (type == 'debit') {
      return true;
    } else if (type == 'credit') {
      return false;
    }
    final transactionUsername =
        transaction['username']?.toString().toLowerCase() ?? '';
    final currentUsername = widget.username.toLowerCase();
    return transactionUsername == currentUsername;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 206, 214, 223),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color.fromARGB(255, 48, 63, 159),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Account Statement',
          style: GoogleFonts.nunito(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        actions: [
          if (!_isLoading && _error == null)
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: _loadStatement,
              tooltip: 'Refresh',
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error_outline,
                          color: Colors.red[600], size: 64),
                      const SizedBox(height: 16),
                      Text(
                        _error!,
                        style: GoogleFonts.nunito(
                          fontSize: 16,
                          color: Colors.red[600],
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadStatement,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _allTransactions.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.receipt_long,
                              color: Colors.grey[400], size: 64),
                          const SizedBox(height: 16),
                          Text(
                            'No transactions found',
                            style: GoogleFonts.nunito(
                              fontSize: 16,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        // Header with full name and current balance
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          color: const Color.fromARGB(255, 48, 63, 159),
                          child: Column(
                            children: [
                              if (_fullName != null && _fullName!.isNotEmpty)
                                Text(
                                  _fullName!,
                                  style: GoogleFonts.nunito(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              if (_fullName != null && _fullName!.isNotEmpty)
                                const SizedBox(height: 8),
                              Text(
                                'Current Balance',
                                style: GoogleFonts.nunito(
                                  fontSize: 14,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _currentBalance != null
                                    ? 'Rs.${_currentBalance!.toStringAsFixed(2)}'
                                    : 'Rs.0.00',
                                style: GoogleFonts.nunito(
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Statement list
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _allTransactions.length,
                            itemBuilder: (context, index) {
                              final transaction = _allTransactions[index];
                              final amount = double.tryParse(
                                      transaction['amount']?.toString() ?? '0') ??
                                  0.0;
                              final isSend = _isSendTransaction(transaction);
                              final timestamp = transaction['timestamp'] ??
                                  transaction['date'] ??
                                  transaction['created_at'];
                              final otherParty =
                                  transaction['secondparty']?.toString();
                              final balanceAfter =
                                  transaction['balance_after'] as double?;

                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Icon(
                                                      isSend
                                                          ? Icons.arrow_upward
                                                          : Icons.arrow_downward,
                                                      color: isSend
                                                          ? Colors.red[700]
                                                          : Colors.green[700],
                                                      size: 20,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        isSend
                                                            ? 'Sent${otherParty != null ? ' to ${otherParty.toUpperCase()}' : ''}'
                                                            : 'Received${otherParty != null ? ' from ${otherParty.toUpperCase()}' : ''}',
                                                        style: GoogleFonts.nunito(
                                                          fontSize: 16,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color: const Color
                                                                  .fromARGB(
                                                              255, 50, 66, 73),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  _formatDate(timestamp),
                                                  style: GoogleFonts.nunito(
                                                    fontSize: 12,
                                                    color: Colors.grey[600],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                '${isSend ? '-' : '+'}Rs.${amount.toStringAsFixed(2)}',
                                                style: GoogleFonts.nunito(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.bold,
                                                  color: isSend
                                                      ? Colors.red[700]
                                                      : Colors.green[700],
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Balance: Rs.${balanceAfter?.toStringAsFixed(2) ?? '0.00'}',
                                                style: GoogleFonts.nunito(
                                                  fontSize: 12,
                                                  color: Colors.grey[700],
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
    );
  }
}

