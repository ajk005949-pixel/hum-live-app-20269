import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../main.dart';
import '../models/coin_pricing_model.dart';
import '../services/hum_live_wallet_api.dart';
import 'super_owner_dashboard_page.dart';
import 'agency_dashboard_page.dart';
import 'streamer_dashboard_page.dart';

enum _WalletAction { recharge, withdrawal }

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  _WalletAction _action = _WalletAction.recharge;
  String? _selectedMethod;
  bool _showMethods = false;
  final TextEditingController _amountController = TextEditingController();
  late final HumLiveWalletApi _walletApi;
  HumLiveWalletBalance? _walletBalance;
  bool _isLoadingBalance = false;
  String? _walletBalanceMessage;
  HumLiveEarningsBalance? _earningsBalance;
  bool _isLoadingEarnings = false;
  String? _earningsBalanceMessage;
  HumLiveWalletHistory? _walletHistory;
  bool _isLoadingHistory = false;
  String? _walletHistoryMessage;
  bool _isSubmittingWithdrawal = false;
  String? _pendingWithdrawalIdempotencyKey;

  @override
  void initState() {
    super.initState();
    _walletApi = HumLiveWalletApi();
    if (_walletApi.isConfigured) {
      _loadWalletBalance();
      _loadEarningsBalance();
      _loadTransactionHistory();
    }
  }

  Future<void> _openDashboard() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage('Please sign in to open your dashboard.');
      return;
    }
    try {
      final token = await user.getIdTokenResult(true);
      final role = token.claims?['role'];
      if (!mounted) return;
      final Widget? page = switch (role) {
        'Super Owner' => const SuperOwnerDashboardPage(),
        'Agency Owner' => const AgencyDashboardPage(),
        'Streamer' => const StreamerDashboardPage(),
        _ => null,
      };
      if (page == null) {
        _showMessage('Dashboard access is available to verified platform roles only.');
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => page),
      );
    } catch (_) {
      if (mounted) _showMessage('Could not verify your dashboard access. Please sign in again.');
    }
  }

  Future<void> _loadWalletBalance() async {
    if (!_walletApi.isConfigured || _isLoadingBalance) return;
    setState(() {
      _isLoadingBalance = true;
      _walletBalanceMessage = null;
    });
    try {
      final balance = await _walletApi.fetchBalance();
      if (!mounted) return;
      setState(() => _walletBalance = balance);
    } on HumLiveApiException catch (error) {
      if (!mounted) return;
      setState(() => _walletBalanceMessage = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _walletBalanceMessage = 'Could not load wallet balance.');
    } finally {
      if (mounted) setState(() => _isLoadingBalance = false);
    }
  }

  Future<void> _loadEarningsBalance() async {
    if (!_walletApi.isConfigured || _isLoadingEarnings) return;
    setState(() {
      _isLoadingEarnings = true;
      _earningsBalanceMessage = null;
    });
    try {
      final balance = await _walletApi.fetchEarnings();
      if (!mounted) return;
      setState(() => _earningsBalance = balance);
    } on HumLiveApiException catch (error) {
      if (!mounted) return;
      setState(() => _earningsBalanceMessage = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _earningsBalanceMessage = 'Could not load earnings balance.');
    } finally {
      if (mounted) setState(() => _isLoadingEarnings = false);
    }
  }

  Future<void> _loadTransactionHistory() async {
    if (!_walletApi.isConfigured || _isLoadingHistory) return;
    setState(() {
      _isLoadingHistory = true;
      _walletHistoryMessage = null;
    });
    try {
      final history = await _walletApi.fetchTransactions();
      if (!mounted) return;
      setState(() => _walletHistory = history);
    } on HumLiveApiException catch (error) {
      if (!mounted) return;
      setState(() => _walletHistoryMessage = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _walletHistoryMessage =
          'Could not load wallet transaction history.');
    } finally {
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  Widget _transactionHistorySection() {
    final history = _walletHistory;
    if (_isLoadingHistory && history == null) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator(color: humPink)),
        ),
      );
    }
    if (history == null || history.transactions.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: humPink.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            const Icon(Icons.receipt_long_outlined,
                size: 30, color: humPink),
            const SizedBox(height: 8),
            Text(
              _walletHistoryMessage ??
                  'No completed wallet transactions yet.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontWeight: FontWeight.w600, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _isLoadingHistory ? null : _loadTransactionHistory,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh history'),
            ),
          ],
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: humPink.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          for (var index = 0;
              index < history.transactions.length;
              index++) ...[
            if (index > 0) const Divider(height: 1),
            Builder(builder: (context) {
              final item = history.transactions[index];
              final isCredit = item.direction == 'credit';
              final label = item.type == 'gift'
                  ? (isCredit ? 'Gift received' : 'Gift sent')
                  : item.type.replaceAll('_', ' ');
              final amount = 'Rs ${(item.amountMinor / 100).toStringAsFixed(2)}';
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: isCredit
                      ? const Color(0xFFE8F5E9)
                      : const Color(0xFFFFE7F2),
                  child: Icon(
                    isCredit ? Icons.arrow_downward : Icons.arrow_upward,
                    color: isCredit ? Colors.green : humPink,
                  ),
                ),
                title: Text(label,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${item.coinAmount} coins · ${item.status} · '
                  '${item.createdAt.toLocal().toString().substring(0, 16)}',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Text(
                  amount,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isCredit ? Colors.green : Colors.black87,
                  ),
                ),
              );
            }),
          ],
          if (history.hasMore)
            const Padding(
              padding: EdgeInsets.all(10),
              child: Text(
                'Showing the latest 50 transactions.',
                style: TextStyle(color: Colors.black54, fontSize: 11),
              ),
            ),
          TextButton.icon(
            onPressed: _isLoadingHistory ? null : _loadTransactionHistory,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh history'),
          ),
        ],
      ),
    );
  }

  static const List<_PaymentMethod> _rechargeMethods = [
    _PaymentMethod('JazzCash', Icons.account_balance_wallet, Color(0xFFE53935)),
    _PaymentMethod('Easypaisa', Icons.phone_android, Color(0xFF43A047)),
    _PaymentMethod('Bank Account', Icons.account_balance, Color(0xFF8E24AA)),
    _PaymentMethod('Google Pay', Icons.payment, Color(0xFF34A853)),
    _PaymentMethod('Google Play', Icons.shop, Color(0xFF4285F4)),
    _PaymentMethod('Visa Debit Card', Icons.credit_card, Color(0xFF3949AB)),
    _PaymentMethod('Credit Card', Icons.credit_card, Color(0xFF5C6BC0)),
  ];

  static const List<_PaymentMethod> _withdrawalMethods = [
    _PaymentMethod('JazzCash', Icons.account_balance_wallet, Color(0xFFE53935)),
    _PaymentMethod('Easypaisa', Icons.phone_android, Color(0xFF43A047)),
    _PaymentMethod('Bank Account / Bank Transfer', Icons.account_balance, Color(0xFF8E24AA)),
  ];

  List<_PaymentMethod> get _methods =>
      _action == _WalletAction.recharge ? _rechargeMethods : _withdrawalMethods;

  static final CoinPricingConfig _coinPricing = CoinPricingConfig.launchDefault;

  int? get _customRechargeCoins {
    final amount = int.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) return null;
    try {
      return humLiveCoinsForCustomRecharge(_coinPricing, amount);
    } on ArgumentError {
      return null;
    }
  }

  Widget _coinPackagePresets() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Coin Packages · 1 PKR = 5 Coins',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black87),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: humLiveRechargePackagesPkr.map((amount) {
            final coins = _coinPricing.coinsForAmountPaisa(amount * 100);
            return ActionChip(
              label: Text('Rs $amount · $coins coins'),
              onPressed: () {
                setState(() {
                  _amountController.text = amount.toString();
                  _amountController.selection = TextSelection.collapsed(
                    offset: _amountController.text.length,
                  );
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 6),
        const Text(
          'Packages are available up to Rs 10,000. For larger purchases, enter any amount you need, including lakhs of rupees. The payment provider will enforce its verified transaction limit.',
          style: TextStyle(color: Colors.black54, fontSize: 12),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _walletApi.close();
    super.dispose();
  }

  void _changeAction(_WalletAction action) {
    setState(() {
      _action = action;
      _selectedMethod = null;
      _showMethods = false;
      _amountController.clear();
    });
  }

  Future<Map<String, String>?> _collectPayoutDetails(String method) async {
    final holder = TextEditingController();
    final mobile = TextEditingController();
    final bank = TextEditingController();
    final iban = TextEditingController();
    final isMobileWallet = method == 'JazzCash' || method == 'Easypaisa';
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('$method payout details'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: holder,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Account holder name'),
              ),
              if (isMobileWallet)
                TextField(
                  controller: mobile,
                  keyboardType: TextInputType.phone,
                  maxLength: 11,
                  decoration: const InputDecoration(
                    labelText: 'Mobile wallet number',
                    hintText: '03XXXXXXXXX',
                  ),
                )
              else ...[
                TextField(
                  controller: bank,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Bank name'),
                ),
                TextField(
                  controller: iban,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Pakistani IBAN'),
                ),
              ],
              const SizedBox(height: 8),
              const Text(
                'These details are encrypted before being saved and are used only for this withdrawal request. No transfer happens automatically.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = holder.text.trim();
              if (name.length < 2) return;
              if (isMobileWallet) {
                final number = mobile.text.replaceAll(RegExp(r'\\s+'), '');
                if (!RegExp(r'^03\\d{9}
    final amountText = _amountController.text.trim();
    final amount = _action == _WalletAction.recharge
        ? int.tryParse(amountText)?.toDouble()
        : double.tryParse(amountText);
    if (amount == null || !amount.isFinite || amount <= 0 ||
        (_action == _WalletAction.recharge && amount != amount.truncateToDouble())) {
      _showMessage('Please enter a valid amount.');
      return;
    }
    if (_selectedMethod == null) {
      _showMessage('Please select a payment method.');
      return;
    }

    if (_action == _WalletAction.recharge) {
      _showMessage('Secure recharge provider is not connected yet. No money was charged.');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage('Please sign in again before requesting a withdrawal.');
      return;
    }

    if (!_walletApi.isConfigured) {
      _showMessage('Secure withdrawal service is not configured. No request was submitted.');
      return;
    }
    if (_isSubmittingWithdrawal) return;
    if (amount < 100 || amount > 1000000) {
      _showMessage('Withdrawal amount must be between Rs 100 and Rs 1,000,000.');
      return;
    }
    final payoutDetails = await _collectPayoutDetails(_selectedMethod!);
    if (payoutDetails == null || !mounted) return;
    setState(() => _isSubmittingWithdrawal = true);
    try {
      final receipt = await _walletApi.submitWithdrawal(
        amountMinor: (amount * 100).round(),
        paymentMethod: _selectedMethod!,
        payoutDetails: payoutDetails,
        idempotencyKey: _pendingWithdrawalIdempotencyKey ??= _newWithdrawalIdempotencyKey(),
      );
      if (!mounted) return;
      _amountController.clear();
      _pendingWithdrawalIdempotencyKey = null;
      await _loadEarningsBalance();
      await _loadTransactionHistory();
      _showMessage(
        receipt.status == 'pending'
            ? 'Withdrawal request submitted for Super Owner review. No money has been transferred.'
            : 'Withdrawal request status: ${receipt.status}.',
      );
    } on HumLiveApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('Could not submit withdrawal request. No transfer was made.');
    } finally {
      if (mounted) setState(() => _isSubmittingWithdrawal = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 11),
        child: Text(title,
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
      );

  Widget _methodTile(_PaymentMethod method) {
    final selected = _selectedMethod == method.name;
    return Card(
      color: Colors.white,
      elevation: selected ? 2 : 1,
      margin: const EdgeInsets.only(bottom: 9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(
          color: selected ? humPink : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: method.color.withOpacity(0.12),
          child: Icon(method.icon, color: method.color),
        ),
        title: Text(method.name,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          method.name == 'Google Play'
              ? 'Google Play billing · recharge only'
              : method.name == 'Visa Debit Card'
                  ? 'Secure provider checkout required'
                  : 'Details will be requested only when secure processing is available',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: selected ? humPink : Colors.grey,
        ),
        onTap: () => setState(() => _selectedMethod = method.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('My Wallet',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: humLightPink,
        elevation: 0,
        iconTheme: const IconThemeData(color: humPink),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [humPink, Color(0xFFE878AD)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.account_balance_wallet,
                      color: Colors.white, size: 27),
                  SizedBox(width: 10),
                  Text('HUM LIVE WALLET',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 17)),
                ]),
                const SizedBox(height: 24),
                const Text('Available Balance',
                    style: TextStyle(color: Colors.white70, fontSize: 14)),
                const SizedBox(height: 7),
                Text(
                  _walletBalance != null
                      ? '${_walletBalance!.coinBalance} Coins'
                      : _isLoadingBalance
                          ? 'Loading...'
                          : 'Not Connected',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 9),
                Text(
                  _walletBalance != null
                      ? 'Verified balance from the HUM LIVE wallet server.'
                      : _walletBalanceMessage ??
                          'Balance appears when the secure wallet server is configured.',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                if (_walletApi.isConfigured && _walletBalance == null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _isLoadingBalance ? null : _loadWalletBalance,
                      icon: const Icon(Icons.refresh, color: Colors.white),
                      label: const Text('Retry',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _openDashboard,
              icon: const Icon(Icons.dashboard_outlined),
              label: const Text('Open My Dashboard'),
              style: OutlinedButton.styleFrom(
                foregroundColor: humPink,
                side: const BorderSide(color: humPink),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          _sectionTitle('Earnings Balance'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: humPink.withOpacity(0.2)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFFFE7F2),
                  child: Icon(Icons.savings_outlined, color: humPink),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Available Earnings',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        _earningsBalance != null
                            ? 'Rs ${(_earningsBalance!.availableEarningsMinor / 100).toStringAsFixed(2)}'
                            : _isLoadingEarnings
                                ? 'Loading...'
                                : 'Not connected yet',
                        style: const TextStyle(
                          color: Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        _earningsBalance != null
                            ? 'After reserving pending and approved withdrawals.'
                            : _earningsBalanceMessage ??
                                'Verified earnings appear when the secure wallet server is configured.',
                        style: const TextStyle(color: Colors.black45, fontSize: 11),
                      ),
                      if (_earningsBalance != null &&
                          _earningsBalance!.reservedWithdrawalMinor > 0)
                        Text(
                          'Reserved withdrawals: Rs ${(_earningsBalance!.reservedWithdrawalMinor / 100).toStringAsFixed(2)}',
                          style: const TextStyle(color: Colors.black54, fontSize: 11),
                        ),
                    ],
                  ),
                ),
                if (_walletApi.isConfigured)
                  IconButton(
                    tooltip: 'Refresh earnings',
                    onPressed: _isLoadingEarnings ? null : _loadEarningsBalance,
                    icon: const Icon(Icons.refresh, color: humPink),
                  )
                else
                  const Icon(Icons.lock_outline, color: Colors.black38),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SegmentedButton<_WalletAction>(
            segments: const [
              ButtonSegment(
                value: _WalletAction.recharge,
                icon: Icon(Icons.add_circle_outline),
                label: Text('Recharge'),
              ),
              ButtonSegment(
                value: _WalletAction.withdrawal,
                icon: Icon(Icons.payments_outlined),
                label: Text('Withdraw'),
              ),
            ],
            selected: {_action},
            onSelectionChanged: (selection) => _changeAction(selection.first),
            style: ButtonStyle(
              foregroundColor: MaterialStateProperty.resolveWith(
                (states) => states.contains(MaterialState.selected)
                    ? Colors.white
                    : humPink,
              ),
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? humPink
                    : Colors.white,
              ),
            ),
          ),
          _sectionTitle(_action == _WalletAction.recharge
              ? 'Recharge Wallet'
              : 'Withdraw Earnings'),
          Text(
            _action == _WalletAction.recharge
                ? 'Enter the amount you want to add to your wallet.'
                : 'Enter the amount you want to withdraw. Withdrawal requests will require Super Owner approval.',
            style: const TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            inputFormatters: _action == _WalletAction.recharge
                ? [FilteringTextInputFormatter.digitsOnly]
                : const [],
            maxLength: _action == _WalletAction.recharge ? 18 : null,
            decoration: InputDecoration(
              labelText: 'Amount (PKR)',
              hintText: _action == _WalletAction.recharge
                  ? 'e.g. 25000, 100000, 500000'
                  : 'Enter amount',
              prefixIcon: const Icon(Icons.currency_exchange, color: humPink),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                  borderSide: BorderSide.none),
            ),
            onChanged: (_) {
              if (_action == _WalletAction.recharge) setState(() {});
            },
          ),
          if (_action == _WalletAction.recharge) ...[
            const SizedBox(height: 14),
            _coinPackagePresets(),
            const SizedBox(height: 8),
            if (_customRechargeCoins != null)
              Text(
                'Estimated coins: ${_customRechargeCoins!} · 1 PKR = 5 Coins',
                style: const TextStyle(
                  color: humPink,
                  fontWeight: FontWeight.bold,
                ),
              )
            else
              const Text(
                'Enter a whole amount in PKR to preview your coins.',
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
          ],
          const SizedBox(height: 18),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _showMethods = !_showMethods),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: humPink.withOpacity(0.35)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.account_balance_wallet_outlined, color: humPink),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _action == _WalletAction.recharge
                              ? 'Select Payment Method'
                              : 'Select Withdrawal Method',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _selectedMethod ?? 'Choose a method to continue',
                          style: const TextStyle(color: Colors.black54, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Icon(_showMethods ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      color: humPink),
                ],
              ),
            ),
          ),
          if (_showMethods) ...[
            const SizedBox(height: 10),
            for (final method in _methods) _methodTile(method),
          ],
          const SizedBox(height: 8),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _isSubmittingWithdrawal ? null : _continueTransaction,
              style: ElevatedButton.styleFrom(
                backgroundColor: humPink,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13)),
              ),
              child: _isSubmittingWithdrawal
                  ? const SizedBox(
                      width: 22, height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                _action == _WalletAction.recharge
                    ? 'Continue to Recharge'
                    : 'Submit Withdrawal Request',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          _sectionTitle('Transaction History'),
          _transactionHistorySection(),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: humPink.withOpacity(0.25)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline, color: humPink),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Privacy and security: HUM LIVE will not save your JazzCash, Easypaisa, bank or card details for future use. Payment destination details must be entered afresh for each transaction through a secure provider. Card numbers and CVV must never be stored by HUM LIVE. Payment processing is not enabled yet.',
                    style: TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Center(
            child: Text('HUM LIVE WALLET',
                style: TextStyle(
                    color: humPink,
                    fontWeight: FontWeight.bold,
                    fontSize: 17)),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _PaymentMethod {
  final String name;
  final IconData icon;
  final Color color;

  const _PaymentMethod(this.name, this.icon, this.color);
}
).hasMatch(number)) return;
                Navigator.pop(dialogContext, {
                  'accountHolderName': name,
                  'mobileNumber': number,
                });
              } else {
                final bankName = bank.text.trim();
                final bankIban = iban.text.replaceAll(RegExp(r'\\s+'), '').toUpperCase();
                if (bankName.length < 2 ||
                    !RegExp(r'^PK\\d{2}[A-Z0-9]{20,22}
    final amountText = _amountController.text.trim();
    final amount = _action == _WalletAction.recharge
        ? int.tryParse(amountText)?.toDouble()
        : double.tryParse(amountText);
    if (amount == null || !amount.isFinite || amount <= 0 ||
        (_action == _WalletAction.recharge && amount != amount.truncateToDouble())) {
      _showMessage('Please enter a valid amount.');
      return;
    }
    if (_selectedMethod == null) {
      _showMessage('Please select a payment method.');
      return;
    }

    if (_action == _WalletAction.recharge) {
      _showMessage('Secure recharge provider is not connected yet. No money was charged.');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage('Please sign in again before requesting a withdrawal.');
      return;
    }

    // Do not let the mobile client create financial requests directly.
    // This action stays safely blocked until the authenticated Worker endpoint,
    // server-side balance checks, audit ledger and approval flow are available.
    _showMessage(
      'Secure withdrawal service is not connected yet. No request was submitted and no money was transferred.',
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 11),
        child: Text(title,
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
      );

  Widget _methodTile(_PaymentMethod method) {
    final selected = _selectedMethod == method.name;
    return Card(
      color: Colors.white,
      elevation: selected ? 2 : 1,
      margin: const EdgeInsets.only(bottom: 9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(
          color: selected ? humPink : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: method.color.withOpacity(0.12),
          child: Icon(method.icon, color: method.color),
        ),
        title: Text(method.name,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          method.name == 'Google Play'
              ? 'Google Play billing · recharge only'
              : method.name == 'Visa Debit Card'
                  ? 'Secure provider checkout required'
                  : 'Details will be requested only when secure processing is available',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: selected ? humPink : Colors.grey,
        ),
        onTap: () => setState(() => _selectedMethod = method.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('My Wallet',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: humLightPink,
        elevation: 0,
        iconTheme: const IconThemeData(color: humPink),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [humPink, Color(0xFFE878AD)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.account_balance_wallet,
                      color: Colors.white, size: 27),
                  SizedBox(width: 10),
                  Text('HUM LIVE WALLET',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 17)),
                ]),
                const SizedBox(height: 24),
                const Text('Available Balance',
                    style: TextStyle(color: Colors.white70, fontSize: 14)),
                const SizedBox(height: 7),
                Text(
                  _walletBalance != null
                      ? '${_walletBalance!.coinBalance} Coins'
                      : _isLoadingBalance
                          ? 'Loading...'
                          : 'Not Connected',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 9),
                Text(
                  _walletBalance != null
                      ? 'Verified balance from the HUM LIVE wallet server.'
                      : _walletBalanceMessage ??
                          'Balance appears when the secure wallet server is configured.',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                if (_walletApi.isConfigured && _walletBalance == null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _isLoadingBalance ? null : _loadWalletBalance,
                      icon: const Icon(Icons.refresh, color: Colors.white),
                      label: const Text('Retry',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _openDashboard,
              icon: const Icon(Icons.dashboard_outlined),
              label: const Text('Open My Dashboard'),
              style: OutlinedButton.styleFrom(
                foregroundColor: humPink,
                side: const BorderSide(color: humPink),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          _sectionTitle('Earnings Balance'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: humPink.withOpacity(0.2)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFFFE7F2),
                  child: Icon(Icons.savings_outlined, color: humPink),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Available Earnings',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        _earningsBalance != null
                            ? 'Rs ${(_earningsBalance!.availableEarningsMinor / 100).toStringAsFixed(2)}'
                            : _isLoadingEarnings
                                ? 'Loading...'
                                : 'Not connected yet',
                        style: const TextStyle(
                          color: Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        _earningsBalance != null
                            ? 'After reserving pending and approved withdrawals.'
                            : _earningsBalanceMessage ??
                                'Verified earnings appear when the secure wallet server is configured.',
                        style: const TextStyle(color: Colors.black45, fontSize: 11),
                      ),
                      if (_earningsBalance != null &&
                          _earningsBalance!.reservedWithdrawalMinor > 0)
                        Text(
                          'Reserved withdrawals: Rs ${(_earningsBalance!.reservedWithdrawalMinor / 100).toStringAsFixed(2)}',
                          style: const TextStyle(color: Colors.black54, fontSize: 11),
                        ),
                    ],
                  ),
                ),
                if (_walletApi.isConfigured)
                  IconButton(
                    tooltip: 'Refresh earnings',
                    onPressed: _isLoadingEarnings ? null : _loadEarningsBalance,
                    icon: const Icon(Icons.refresh, color: humPink),
                  )
                else
                  const Icon(Icons.lock_outline, color: Colors.black38),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SegmentedButton<_WalletAction>(
            segments: const [
              ButtonSegment(
                value: _WalletAction.recharge,
                icon: Icon(Icons.add_circle_outline),
                label: Text('Recharge'),
              ),
              ButtonSegment(
                value: _WalletAction.withdrawal,
                icon: Icon(Icons.payments_outlined),
                label: Text('Withdraw'),
              ),
            ],
            selected: {_action},
            onSelectionChanged: (selection) => _changeAction(selection.first),
            style: ButtonStyle(
              foregroundColor: MaterialStateProperty.resolveWith(
                (states) => states.contains(MaterialState.selected)
                    ? Colors.white
                    : humPink,
              ),
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? humPink
                    : Colors.white,
              ),
            ),
          ),
          _sectionTitle(_action == _WalletAction.recharge
              ? 'Recharge Wallet'
              : 'Withdraw Earnings'),
          Text(
            _action == _WalletAction.recharge
                ? 'Enter the amount you want to add to your wallet.'
                : 'Enter the amount you want to withdraw. Withdrawal requests will require Super Owner approval.',
            style: const TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            inputFormatters: _action == _WalletAction.recharge
                ? [FilteringTextInputFormatter.digitsOnly]
                : const [],
            maxLength: _action == _WalletAction.recharge ? 18 : null,
            decoration: InputDecoration(
              labelText: 'Amount (PKR)',
              hintText: _action == _WalletAction.recharge
                  ? 'e.g. 25000, 100000, 500000'
                  : 'Enter amount',
              prefixIcon: const Icon(Icons.currency_exchange, color: humPink),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                  borderSide: BorderSide.none),
            ),
            onChanged: (_) {
              if (_action == _WalletAction.recharge) setState(() {});
            },
          ),
          if (_action == _WalletAction.recharge) ...[
            const SizedBox(height: 14),
            _coinPackagePresets(),
            const SizedBox(height: 8),
            if (_customRechargeCoins != null)
              Text(
                'Estimated coins: ${_customRechargeCoins!} · 1 PKR = 5 Coins',
                style: const TextStyle(
                  color: humPink,
                  fontWeight: FontWeight.bold,
                ),
              )
            else
              const Text(
                'Enter a whole amount in PKR to preview your coins.',
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
          ],
          const SizedBox(height: 18),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _showMethods = !_showMethods),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: humPink.withOpacity(0.35)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.account_balance_wallet_outlined, color: humPink),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _action == _WalletAction.recharge
                              ? 'Select Payment Method'
                              : 'Select Withdrawal Method',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _selectedMethod ?? 'Choose a method to continue',
                          style: const TextStyle(color: Colors.black54, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Icon(_showMethods ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      color: humPink),
                ],
              ),
            ),
          ),
          if (_showMethods) ...[
            const SizedBox(height: 10),
            for (final method in _methods) _methodTile(method),
          ],
          const SizedBox(height: 8),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _continueTransaction,
              style: ElevatedButton.styleFrom(
                backgroundColor: humPink,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13)),
              ),
              child: Text(
                _action == _WalletAction.recharge
                    ? 'Continue to Recharge'
                    : 'Submit Withdrawal Request',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          _sectionTitle('Transaction History'),
          _transactionHistorySection(),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: humPink.withOpacity(0.25)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline, color: humPink),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Privacy and security: HUM LIVE will not save your JazzCash, Easypaisa, bank or card details for future use. Payment destination details must be entered afresh for each transaction through a secure provider. Card numbers and CVV must never be stored by HUM LIVE. Payment processing is not enabled yet.',
                    style: TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Center(
            child: Text('HUM LIVE WALLET',
                style: TextStyle(
                    color: humPink,
                    fontWeight: FontWeight.bold,
                    fontSize: 17)),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _PaymentMethod {
  final String name;
  final IconData icon;
  final Color color;

  const _PaymentMethod(this.name, this.icon, this.color);
}
).hasMatch(bankIban)) return;
                Navigator.pop(dialogContext, {
                  'accountHolderName': name,
                  'bankName': bankName,
                  'iban': bankIban,
                });
              }
            },
            child: const Text('Securely submit'),
          ),
        ],
      ),
    );
    holder.dispose();
    mobile.dispose();
    bank.dispose();
    iban.dispose();
    return result;
  }

  String _newWithdrawalIdempotencyKey() {
    const alphabet = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random.secure();
    return List.generate(32, (_) => alphabet[random.nextInt(alphabet.length)]).join();
  }

  Future<void> _continueTransaction() async {
    final amountText = _amountController.text.trim();
    final amount = _action == _WalletAction.recharge
        ? int.tryParse(amountText)?.toDouble()
        : double.tryParse(amountText);
    if (amount == null || !amount.isFinite || amount <= 0 ||
        (_action == _WalletAction.recharge && amount != amount.truncateToDouble())) {
      _showMessage('Please enter a valid amount.');
      return;
    }
    if (_selectedMethod == null) {
      _showMessage('Please select a payment method.');
      return;
    }

    if (_action == _WalletAction.recharge) {
      _showMessage('Secure recharge provider is not connected yet. No money was charged.');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage('Please sign in again before requesting a withdrawal.');
      return;
    }

    // Do not let the mobile client create financial requests directly.
    // This action stays safely blocked until the authenticated Worker endpoint,
    // server-side balance checks, audit ledger and approval flow are available.
    _showMessage(
      'Secure withdrawal service is not connected yet. No request was submitted and no money was transferred.',
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 11),
        child: Text(title,
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
      );

  Widget _methodTile(_PaymentMethod method) {
    final selected = _selectedMethod == method.name;
    return Card(
      color: Colors.white,
      elevation: selected ? 2 : 1,
      margin: const EdgeInsets.only(bottom: 9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(
          color: selected ? humPink : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: method.color.withOpacity(0.12),
          child: Icon(method.icon, color: method.color),
        ),
        title: Text(method.name,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          method.name == 'Google Play'
              ? 'Google Play billing · recharge only'
              : method.name == 'Visa Debit Card'
                  ? 'Secure provider checkout required'
                  : 'Details will be requested only when secure processing is available',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: selected ? humPink : Colors.grey,
        ),
        onTap: () => setState(() => _selectedMethod = method.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('My Wallet',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: humLightPink,
        elevation: 0,
        iconTheme: const IconThemeData(color: humPink),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [humPink, Color(0xFFE878AD)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.account_balance_wallet,
                      color: Colors.white, size: 27),
                  SizedBox(width: 10),
                  Text('HUM LIVE WALLET',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 17)),
                ]),
                const SizedBox(height: 24),
                const Text('Available Balance',
                    style: TextStyle(color: Colors.white70, fontSize: 14)),
                const SizedBox(height: 7),
                Text(
                  _walletBalance != null
                      ? '${_walletBalance!.coinBalance} Coins'
                      : _isLoadingBalance
                          ? 'Loading...'
                          : 'Not Connected',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 9),
                Text(
                  _walletBalance != null
                      ? 'Verified balance from the HUM LIVE wallet server.'
                      : _walletBalanceMessage ??
                          'Balance appears when the secure wallet server is configured.',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                if (_walletApi.isConfigured && _walletBalance == null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _isLoadingBalance ? null : _loadWalletBalance,
                      icon: const Icon(Icons.refresh, color: Colors.white),
                      label: const Text('Retry',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _openDashboard,
              icon: const Icon(Icons.dashboard_outlined),
              label: const Text('Open My Dashboard'),
              style: OutlinedButton.styleFrom(
                foregroundColor: humPink,
                side: const BorderSide(color: humPink),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          _sectionTitle('Earnings Balance'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: humPink.withOpacity(0.2)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFFFE7F2),
                  child: Icon(Icons.savings_outlined, color: humPink),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Available Earnings',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        _earningsBalance != null
                            ? 'Rs ${(_earningsBalance!.availableEarningsMinor / 100).toStringAsFixed(2)}'
                            : _isLoadingEarnings
                                ? 'Loading...'
                                : 'Not connected yet',
                        style: const TextStyle(
                          color: Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        _earningsBalance != null
                            ? 'After reserving pending and approved withdrawals.'
                            : _earningsBalanceMessage ??
                                'Verified earnings appear when the secure wallet server is configured.',
                        style: const TextStyle(color: Colors.black45, fontSize: 11),
                      ),
                      if (_earningsBalance != null &&
                          _earningsBalance!.reservedWithdrawalMinor > 0)
                        Text(
                          'Reserved withdrawals: Rs ${(_earningsBalance!.reservedWithdrawalMinor / 100).toStringAsFixed(2)}',
                          style: const TextStyle(color: Colors.black54, fontSize: 11),
                        ),
                    ],
                  ),
                ),
                if (_walletApi.isConfigured)
                  IconButton(
                    tooltip: 'Refresh earnings',
                    onPressed: _isLoadingEarnings ? null : _loadEarningsBalance,
                    icon: const Icon(Icons.refresh, color: humPink),
                  )
                else
                  const Icon(Icons.lock_outline, color: Colors.black38),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SegmentedButton<_WalletAction>(
            segments: const [
              ButtonSegment(
                value: _WalletAction.recharge,
                icon: Icon(Icons.add_circle_outline),
                label: Text('Recharge'),
              ),
              ButtonSegment(
                value: _WalletAction.withdrawal,
                icon: Icon(Icons.payments_outlined),
                label: Text('Withdraw'),
              ),
            ],
            selected: {_action},
            onSelectionChanged: (selection) => _changeAction(selection.first),
            style: ButtonStyle(
              foregroundColor: MaterialStateProperty.resolveWith(
                (states) => states.contains(MaterialState.selected)
                    ? Colors.white
                    : humPink,
              ),
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? humPink
                    : Colors.white,
              ),
            ),
          ),
          _sectionTitle(_action == _WalletAction.recharge
              ? 'Recharge Wallet'
              : 'Withdraw Earnings'),
          Text(
            _action == _WalletAction.recharge
                ? 'Enter the amount you want to add to your wallet.'
                : 'Enter the amount you want to withdraw. Withdrawal requests will require Super Owner approval.',
            style: const TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            inputFormatters: _action == _WalletAction.recharge
                ? [FilteringTextInputFormatter.digitsOnly]
                : const [],
            maxLength: _action == _WalletAction.recharge ? 18 : null,
            decoration: InputDecoration(
              labelText: 'Amount (PKR)',
              hintText: _action == _WalletAction.recharge
                  ? 'e.g. 25000, 100000, 500000'
                  : 'Enter amount',
              prefixIcon: const Icon(Icons.currency_exchange, color: humPink),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                  borderSide: BorderSide.none),
            ),
            onChanged: (_) {
              if (_action == _WalletAction.recharge) setState(() {});
            },
          ),
          if (_action == _WalletAction.recharge) ...[
            const SizedBox(height: 14),
            _coinPackagePresets(),
            const SizedBox(height: 8),
            if (_customRechargeCoins != null)
              Text(
                'Estimated coins: ${_customRechargeCoins!} · 1 PKR = 5 Coins',
                style: const TextStyle(
                  color: humPink,
                  fontWeight: FontWeight.bold,
                ),
              )
            else
              const Text(
                'Enter a whole amount in PKR to preview your coins.',
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
          ],
          const SizedBox(height: 18),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _showMethods = !_showMethods),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: humPink.withOpacity(0.35)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.account_balance_wallet_outlined, color: humPink),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _action == _WalletAction.recharge
                              ? 'Select Payment Method'
                              : 'Select Withdrawal Method',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _selectedMethod ?? 'Choose a method to continue',
                          style: const TextStyle(color: Colors.black54, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Icon(_showMethods ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      color: humPink),
                ],
              ),
            ),
          ),
          if (_showMethods) ...[
            const SizedBox(height: 10),
            for (final method in _methods) _methodTile(method),
          ],
          const SizedBox(height: 8),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _continueTransaction,
              style: ElevatedButton.styleFrom(
                backgroundColor: humPink,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13)),
              ),
              child: Text(
                _action == _WalletAction.recharge
                    ? 'Continue to Recharge'
                    : 'Submit Withdrawal Request',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          _sectionTitle('Transaction History'),
          _transactionHistorySection(),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: humPink.withOpacity(0.25)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline, color: humPink),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Privacy and security: HUM LIVE will not save your JazzCash, Easypaisa, bank or card details for future use. Payment destination details must be entered afresh for each transaction through a secure provider. Card numbers and CVV must never be stored by HUM LIVE. Payment processing is not enabled yet.',
                    style: TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Center(
            child: Text('HUM LIVE WALLET',
                style: TextStyle(
                    color: humPink,
                    fontWeight: FontWeight.bold,
                    fontSize: 17)),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _PaymentMethod {
  final String name;
  final IconData icon;
  final Color color;

  const _PaymentMethod(this.name, this.icon, this.color);
}
