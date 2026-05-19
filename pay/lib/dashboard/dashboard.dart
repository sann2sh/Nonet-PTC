import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:animated_text_kit/animated_text_kit.dart';
import 'dollarsign_background.dart';
import 'account_details_page.dart';
import '/api/balance.dart';
import '/api/transactions.dart';
import '/helpers/navigation_observer.dart';
import '/helpers/status.dart';
import '/helpers/connection_status.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import '/secure_storage/secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '/transactions/paypage.dart';
import '/transactions/receivepage.dart';
import '/transactions/paypage.dart';
import '/transactions/receivepage.dart';
import 'statement_page.dart';
import 'topup_page.dart';

import 'package:pay/map/screens/transit_planner_screen.dart';

class DashboardPage extends StatefulWidget {
  final String username;
  const DashboardPage({
    super.key,
    required this.username,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> with RouteAware {
  bool? _isOnline;
  late StreamSubscription<bool> _statusSubscription;
  bool _isRouteAwareSubscribed = false;

  bool isLoading = true;
  bool greetingShown = false;

  String? _result;
  String? _as_of;
  bool _loading = false;

  // Transactions state
  List<Map<String, dynamic>> _transactions = [];
  bool _loadingTransactions = false;
  String? _transactionsError;

  // Profile photo state
  Uint8List? _profilePhotoBytes;

  void _refreshDashboardData() {
    _getBalance();
    _getTransactions();
    _loadProfilePhoto();
  }

  Future<void> _loadProfilePhoto() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/profile_${widget.username}.jpg');
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        if (mounted) {
          setState(() => _profilePhotoBytes = bytes);
        }
      } else {
        if (mounted) {
          setState(() => _profilePhotoBytes = null);
        }
      }
    } catch (_) {
      // Ignore errors silently
      if (mounted) {
        setState(() => _profilePhotoBytes = null);
      }
    }
  }

  void _openAccountDetails() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AccountDetailsPage(username: widget.username),
      ),
    );
  }

  Future<void> _handleBackButton() async {
    // Show confirmation dialog
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Exit App?',
          style: GoogleFonts.nunito(
            fontWeight: FontWeight.bold,
            color: const Color.fromARGB(255, 48, 63, 159),
          ),
        ),
        content: Text(
          'Tussi na jao🥺',
          style: GoogleFonts.nunito(fontSize: 18),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.nunito(
                color: Colors.grey[600],
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'Exit',
              style: GoogleFonts.nunito(
                color: const Color.fromARGB(255, 48, 63, 159),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (shouldExit == true) {
      // Fully terminate the app from background processes
      exit(0);
    }
  }

  void _getBalance() async {
    if (_isOnline == true) {
      final username = widget.username;
      setState(() {
        _loading = true;
        _result = null;
      });
      try {
        final data = await UserApi.fetchUserInfo(username);
        setState(() => _result = data['balance'].toString());
        setState(() => _as_of = DateTime.now().toString());
        await user_secureStorage.write(key: 'balance', value: _result);
        await user_secureStorage.write(
            key: 'as_of', value: DateTime.now().toString());
      } catch (e) {
        // Error handling - could be displayed in UI if needed
        print('Error fetching balance: $e');
      }
      setState(() {
        _loading = false;
      });
    } else {
      final storedbalance = await user_secureStorage.read(key: 'balance');
      final stored_as_of = await user_secureStorage.read(key: 'as_of');
      setState(() {
        _result = storedbalance;
        _as_of = stored_as_of;
      });
    }
  }

  void _getTransactions() async {
    if (_isOnline == true) {
      final username = widget.username;
      setState(() {
        _loadingTransactions = true;
        _transactionsError = null;
      });
      try {
        final transactions =
            await TransactionsApi.fetchRecentTransactions(username);
        setState(() {
          _transactions = transactions;
          _loadingTransactions = false;
        });
      } catch (e) {
        setState(() {
          _transactionsError = e.toString();
          _loadingTransactions = false;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _refreshDashboardData();

    _isOnline = ConnectionStatus().isOnline; // initial value
    _statusSubscription = ConnectionStatus().statusStream.listen((online) {
      setState(() {
        _isOnline = online;
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!_isRouteAwareSubscribed && route is PageRoute) {
      appRouteObserver.subscribe(this, route);
      _isRouteAwareSubscribed = true;
    }
  }

  @override
  void dispose() {
    _statusSubscription.cancel();
    if (_isRouteAwareSubscribed) {
      appRouteObserver.unsubscribe(this);
      _isRouteAwareSubscribed = false;
    }
    super.dispose();
  }

  @override
  void didPush() {
    _refreshDashboardData();
    super.didPush();
  }

  @override
  void didPopNext() {
    _refreshDashboardData();
    super.didPopNext();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        await _handleBackButton();
        return false; // Prevent default back button behavior
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: const Color.fromARGB(255, 206, 214, 223),
        appBar: DashboardAppBar(
          username: widget.username,
          greetingShown: greetingShown,
          onGreetingFinished: () => setState(() => greetingShown = true),
          onAccountTap: _openAccountDetails,
          profilePhotoBytes: _profilePhotoBytes,
        ),
        body: Stack(
          children: [
            ConnectionStatusDot(isOnline: _isOnline),
            const DollarScribbleBackground(),
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(16, kToolbarHeight + 32, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  /// --- Main content here ---
                  AccountBalanceCard(
                    isLoading: _loading,
                    accountBalance:
                        _result == null ? null : double.tryParse(_result!),
                    onRefresh: _getBalance,
                    isOnline: _isOnline,
                    asOf: _as_of,
                  ),
                  const SizedBox(height: 20),
                  // View Statement button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => StatementPage(
                                username: widget.username,
                                currentBalance: _result == null
                                    ? null
                                    : double.tryParse(_result!),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(
                          Icons.description_outlined,
                          color: Color.fromARGB(255, 48, 63, 159),
                        ),
                        label: Text(
                          'View Statement',
                          style: GoogleFonts.nunito(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: const Color.fromARGB(255, 48, 63, 159),
                          ),
                        ),
                      ),
                    ],
                  ),
                  RecentTransactions(
                    transactions: _transactions,
                    isLoading: _loadingTransactions,
                    error: _transactionsError,
                    onRefresh: _getTransactions,
                    isOnline: _isOnline,
                    username: widget.username,
                  ),

                  // ------- Add these three lines to pin buttons to bottom -------
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        backgroundColor: Colors.white,
                        foregroundColor: const Color.fromARGB(255, 48, 63, 159),
                        elevation: 4,
                      ),
                      icon: const Icon(Icons.departure_board, size: 28),
                      label: const Text(
                        'Transit Planner',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const TransitPlannerScreen()),
                        );
                      },
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            backgroundColor:
                                const Color.fromARGB(255, 48, 63, 159),
                          ),
                          icon: const Icon(Icons.send,
                              size: 28,
                              color: Color.fromARGB(255, 255, 255, 255)),
                          label: const Text('Pay',
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Color.fromARGB(255, 255, 255, 255))),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => PayPage()),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            backgroundColor:
                                const Color.fromARGB(255, 255, 255, 255),
                          ),
                          icon: const Icon(Icons.qr_code,
                              size: 28,
                              color: const Color.fromARGB(255, 48, 63, 159)),
                          label: const Text('Receive',
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      const Color.fromARGB(255, 48, 63, 159))),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => QrScannerPage()),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  // ------- End of button section -------
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== Sub-widgets ====================

// AppBar with animated greeting
class DashboardAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String username;
  final bool greetingShown;
  final VoidCallback onGreetingFinished;
  final VoidCallback onAccountTap;
  final Uint8List? profilePhotoBytes;

  const DashboardAppBar({
    super.key,
    required this.username,
    required this.greetingShown,
    required this.onGreetingFinished,
    required this.onAccountTap,
    this.profilePhotoBytes,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      elevation: 0,
      backgroundColor: Colors.transparent,
      automaticallyImplyLeading: false, // Prevent default back arrow
      leading: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: IconButton(
          alignment: Alignment.center,
          padding: EdgeInsets.zero,
          onPressed: onAccountTap,
          tooltip: 'Account details',
          icon: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color.fromARGB(255, 48, 63, 159),
                width: 2,
              ),
            ),
            child: profilePhotoBytes != null
                ? ClipOval(
                    child: Image.memory(
                      profilePhotoBytes!,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                    ),
                  )
                : const Center(
                    child: Icon(
                      Icons.manage_accounts_rounded,
                      color: Color.fromARGB(255, 48, 63, 159),
                      size: 40,
                    ),
                  ),
          ),
        ),
      ),
      titleSpacing: 8,
      title: Align(
        alignment: Alignment.centerLeft,
        child: greetingShown
            ? Text(
                'Yo, ${username.toUpperCase()}!',
                style: GoogleFonts.nunito(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: Colors.indigo[700],
                ),
              )
            : FutureBuilder(
                future: Future.delayed(const Duration(milliseconds: 750)),
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const SizedBox.shrink();
                  }
                  return AnimatedTextKit(
                    repeatForever: false,
                    isRepeatingAnimation: false,
                    totalRepeatCount: 1,
                    animatedTexts: [
                      TyperAnimatedText(
                        'Yo, ${username.toUpperCase()}!',
                        textStyle: GoogleFonts.nunito(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: Colors.indigo[700],
                        ),
                        speed: const Duration(milliseconds: 50),
                      ),
                    ],
                    onFinished: onGreetingFinished,
                  );
                },
              ),
      ),
    );
  }
}

class AccountBalanceCard extends StatelessWidget {
  final bool isLoading;
  final double? accountBalance;
  final VoidCallback? onRefresh;
  final bool? isOnline; // <-- add this
  final String? asOf; // <-- NEW!

  const AccountBalanceCard({
    super.key,
    required this.isLoading,
    required this.accountBalance,
    required this.onRefresh,
    required this.isOnline, // <-- add this
    required this.asOf,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      shadowColor: const Color.fromARGB(255, 162, 196, 219),
      color: const Color.fromARGB(255, 210, 221, 238),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Title and Refresh Button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Account Balance",
                  style: GoogleFonts.nunito(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: const Color.fromARGB(255, 50, 66, 73),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Color(0xFF303F9F), size: 24),
                  onPressed: onRefresh,
                  tooltip: 'Refresh Balance',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 15),

            // Row 2: Balance and Topup Button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                isLoading
                    ? const SizedBox(
                        height: 36,
                        child: CircularProgressIndicator())
                    : Text(
                        accountBalance == null
                            ? "XXXX"
                            : "Rs.${accountBalance!.toStringAsFixed(2)}",
                        style: GoogleFonts.nunito(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: const Color.fromARGB(255, 48, 63, 159),
                        ),
                      ),
                Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFF303F9F),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const TopupPage()),
                      );
                    },
                    icon: const Icon(Icons.add, color: Colors.white, size: 24),
                    tooltip: 'Topup Balance',
                    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 10),
            
            // Sync Status (Offline Mode)
            if (isOnline == false && asOf != null)
              Text(
                "Last synced: ${_formatAsOf(asOf!)}",
                style: GoogleFonts.nunito(
                  fontSize: 12,
                  color: Colors.red[600],
                  fontStyle: FontStyle.italic,
                ),
              ),
            if (isOnline == false)
              Text(
                "Showing last available balance (offline mode)",
                style: GoogleFonts.nunito(
                  fontSize: 12,
                  color: Colors.red[400],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _formatAsOf(String asOf) {
    // Example: parse and format date/time, else just return as is.
    try {
      final dt = DateTime.parse(asOf);
      // Example format: '2024-07-31 20:38:25'
      return "${dt.year}-${_two(dt.month)}-${_two(dt.day)} ${_two(dt.hour)}:${_two(dt.minute)}";
    } catch (_) {
      return asOf;
    }
  }

  static String _two(int x) => x.toString().padLeft(2, '0');
}
// ========== Add further widgets below for each new dashboard section ==========

class RecentTransactions extends StatelessWidget {
  final List<Map<String, dynamic>> transactions;
  final bool isLoading;
  final String? error;
  final VoidCallback? onRefresh;
  final bool? isOnline;
  final String username;

  const RecentTransactions({
    super.key,
    required this.transactions,
    required this.isLoading,
    required this.username,
    this.error,
    this.onRefresh,
    this.isOnline,
  });

  String _formatDate(dynamic timestamp) {
    if (timestamp == null) return 'Unknown';

    DateTime dt;
    try {
      // Handle Unix timestamp (integer or string representation)
      if (timestamp is int) {
        // Unix timestamp in seconds, convert to milliseconds
        dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
      } else if (timestamp is String) {
        // Try parsing as Unix timestamp first (numeric string)
        final intValue = int.tryParse(timestamp);
        if (intValue != null && intValue > 1000000000) {
          // Looks like a Unix timestamp (seconds since epoch)
          dt = DateTime.fromMillisecondsSinceEpoch(intValue * 1000);
        } else {
          // Try parsing as ISO date string (from PHP date field)
          dt = DateTime.parse(timestamp);
        }
      } else if (timestamp is num) {
        // Handle double/num types
        dt = DateTime.fromMillisecondsSinceEpoch(timestamp.toInt() * 1000);
      } else {
        return 'Unknown';
      }

      final now = DateTime.now();
      final difference = now.difference(dt);

      // Handle negative difference (future dates) gracefully
      if (difference.isNegative) {
        return 'Just now';
      }

      if (difference.inDays == 0) {
        if (difference.inHours == 0) {
          if (difference.inMinutes == 0) {
            return 'Just now';
          }
          return '${difference.inMinutes}m ago';
        }
        return '${difference.inHours}h ago';
      } else if (difference.inDays == 1) {
        return 'Yesterday';
      } else if (difference.inDays < 7) {
        return '${difference.inDays}d ago';
      } else {
        return "${dt.year}-${_two(dt.month)}-${_two(dt.day)}";
      }
    } catch (e) {
      print(
          'Error formatting date: $e, timestamp: $timestamp (type: ${timestamp.runtimeType})');
      return 'Unknown';
    }
  }

  String _two(int x) => x.toString().padLeft(2, '0');

  bool _isSendTransaction(Map<String, dynamic> transaction) {
    // Check the transaction type: 'debit' means sent, 'credit' means received
    final type = transaction['type']?.toString().toLowerCase() ?? '';

    // If type is 'debit', the user sent money (username is the sender)
    // If type is 'credit', the user received money (username is the receiver)
    if (type == 'debit') {
      return true; // User sent money
    } else if (type == 'credit') {
      return false; // User received money
    }

    // Fallback: check if username matches the transaction username (sender)
    // If username matches transaction username, it's a send
    final transactionUsername =
        transaction['username']?.toString().toLowerCase() ?? '';
    final currentUsername = username.toLowerCase();
    return transactionUsername == currentUsername;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      shadowColor: const Color.fromARGB(255, 162, 196, 219),
      color: const Color.fromARGB(255, 210, 221, 238),
      child: Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Easy History",
                  style: GoogleFonts.nunito(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: const Color.fromARGB(255, 50, 66, 73),
                  ),
                ),
                if (onRefresh != null && isOnline == true)
                  IconButton(
                    icon: const Icon(Icons.refresh,
                        color: Color.fromARGB(255, 48, 63, 159)),
                    onPressed: onRefresh,
                    tooltip: 'Refresh Transactions',
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (isLoading)
              const Padding(
                padding: EdgeInsets.all(24.0),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Icon(Icons.error_outline, color: Colors.red[600], size: 48),
                    const SizedBox(height: 8),
                    Text(
                      'Error loading transactions',
                      style: GoogleFonts.nunito(
                        color: Colors.red[600],
                        fontSize: 14,
                      ),
                    ),
                    if (onRefresh != null && isOnline == true)
                      TextButton(
                        onPressed: onRefresh,
                        child: const Text('Retry'),
                      ),
                  ],
                ),
              )
            else if (transactions.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.receipt_long,
                          color: Colors.grey[400], size: 48),
                      const SizedBox(height: 8),
                      Text(
                        'No transactions yet',
                        style: GoogleFonts.nunito(
                          color: Colors.grey[600],
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  itemCount:
                      transactions.length > 10 ? 10 : transactions.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final transaction = transactions[index];
                    final amount = transaction['amount']?.toString() ?? '0';
                    final isSend = _isSendTransaction(transaction);
                    // Use timestamp (Unix timestamp) or date field
                    final timestamp = transaction['timestamp'] ??
                        transaction['date'] ??
                        transaction['created_at'];

                    // Get second party for display
                    // For debit (sent): otherParty is secondparty (receiver)
                    // For credit (received): otherParty is secondparty (sender)
                    // In both cases, the other party is stored in secondparty
                    final otherParty = transaction['secondparty']?.toString();

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      leading: CircleAvatar(
                        backgroundColor:
                            isSend ? Colors.red[100] : Colors.green[100],
                        child: Icon(
                          isSend ? Icons.arrow_upward : Icons.arrow_downward,
                          color: isSend ? Colors.red[700] : Colors.green[700],
                        ),
                      ),
                      title: Text(
                        isSend
                            ? 'Sent${otherParty != null ? ' to ${otherParty.toUpperCase()}' : ''}'
                            : 'Received${otherParty != null ? ' from ${otherParty.toUpperCase()}' : ''}',
                        style: GoogleFonts.nunito(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color.fromARGB(255, 50, 66, 73),
                        ),
                      ),
                      subtitle: Text(
                        _formatDate(timestamp),
                        style: GoogleFonts.nunito(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                      trailing: Text(
                        '${isSend ? '-' : '+'}Rs.${double.tryParse(amount)?.toStringAsFixed(2) ?? amount}',
                        style: GoogleFonts.nunito(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isSend ? Colors.red[700] : Colors.green[700],
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (isOnline == false && transactions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Text(
                  "Showing cached transactions (offline mode)",
                  style: GoogleFonts.nunito(
                    fontSize: 11,
                    color: Colors.red[400],
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
