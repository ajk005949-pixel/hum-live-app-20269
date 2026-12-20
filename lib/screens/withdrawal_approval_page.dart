import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../main.dart';
import '../services/hum_live_wallet_api.dart';

class WithdrawalApprovalPage extends StatefulWidget {
  const WithdrawalApprovalPage({super.key});

  @override
  State<WithdrawalApprovalPage> createState() => _WithdrawalApprovalPageState();
}

class _WithdrawalApprovalPageState extends State<WithdrawalApprovalPage> {
  late final HumLiveWalletApi _walletApi;
  bool _checkingAccess = true;
  bool _isSuperOwner = false;
  bool _loading = false;
  String? _accessError;
  String? _loadError;
  List<HumLivePendingWithdrawal> _requests = const [];
  final Set<String> _processing = {};

  @override
  void initState() {
    super.initState();
    _walletApi = HumLiveWalletApi();
    _verifySuperOwner();
  }

  @override
  void dispose() {
    _walletApi.close();
    super.dispose();
  }

  Future<void> _verifySuperOwner() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw StateError('Please sign in again.');
      final token = await user.getIdTokenResult(true);
      final claims = token.claims ?? <String, dynamic>{};
      final allowed = claims['role'] == 'Super Owner';
      if (!mounted) return;
      setState(() {
        _isSuperOwner = allowed;
        _checkingAccess = false;
        if (!allowed) _accessError = 'Only the verified Super Owner can review withdrawals.';
      });
      if (allowed) await _loadRequests();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _checkingAccess = false;
        _accessError = 'Could not verify Super Owner access. Please sign in again.';
      });
    }
  }

  Future<void> _loadRequests() async {
    if (!_isSuperOwner || _loading) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final requests = await _walletApi.fetchPendingWithdrawals();
      if (!mounted) return;
      setState(() => _requests = requests);
    } on HumLiveApiException catch (error) {
      if (!mounted) return;
      setState(() => _loadError = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'Could not load withdrawal requests.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reject(HumLivePendingWithdrawal request) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reject withdrawal'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          maxLength: 300,
          decoration: const InputDecoration(
            labelText: 'Reason for rejection',
            hintText: 'Enter a reason for the user',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(dialogContext, value);
            },
            child: const Text('Reject request'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || reason.trim().isEmpty) return;
    await _processRequest(request, 'rejected', reason.trim());
  }

  Future<void> _approve(HumLivePendingWithdrawal request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Approve withdrawal?'),
        content: const Text(
          'This records Super Owner approval and releases the request to the payout stage. It does not transfer money or mark the request as paid.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _processRequest(request, 'approved', '');
  }

  Future<void> _processRequest(
    HumLivePendingWithdrawal request,
    String decision,
    String reason,
  ) async {
    if (!_isSuperOwner || _processing.contains(request.requestId)) return;
    setState(() => _processing.add(request.requestId));
    try {
      await _walletApi.decideWithdrawal(
        requestId: request.requestId,
        decision: decision,
        reason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(decision == 'approved'
            ? 'Approved for payout processing. No money has been transferred.'
            : 'Request rejected and reserved balance released.')),
      );
      await _loadRequests();
    } on HumLiveApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not process withdrawal decision.')),
        );
      }
    } finally {
      if (mounted) setState(() => _processing.remove(request.requestId));
    }
  }

  Widget _payoutDetails(HumLivePendingWithdrawal request) {
    final details = request.payoutDetails;
    final rows = <String, String>{
      'Account holder': details['accountHolderName']?.toString() ?? 'Unavailable',
      if (details['mobileNumber'] != null)
        'Mobile wallet number': details['mobileNumber'].toString(),
      if (details['bankName'] != null)
        'Bank': details['bankName'].toString(),
      if (details['iban'] != null)
        'IBAN': details['iban'].toString(),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: humLightPink,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Encrypted payout details · decrypted for Super Owner review',
              style: TextStyle(fontSize: 11, color: Colors.black54)),
          const SizedBox(height: 6),
          for (final entry in rows.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text('${entry.key}: ${entry.value}',
                  style: const TextStyle(fontSize: 13)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Withdrawal Approvals'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          if (_isSuperOwner)
            IconButton(
              onPressed: _loading ? null : _loadRequests,
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh requests',
            ),
        ],
      ),
      body: _checkingAccess
          ? const Center(child: CircularProgressIndicator(color: humPink))
          : !_isSuperOwner
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_accessError ?? 'Access denied.'),
                  ),
                )
              : _loading && _requests.isEmpty
                  ? const Center(child: CircularProgressIndicator(color: humPink))
                  : _loadError != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_loadError!, textAlign: TextAlign.center),
                                const SizedBox(height: 12),
                                ElevatedButton(
                                  onPressed: _loadRequests,
                                  child: const Text('Try again'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _requests.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.inbox_outlined, size: 54, color: humPink),
                                  SizedBox(height: 12),
                                  Text('No pending withdrawal requests.'),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(14),
                              itemCount: _requests.length,
                              itemBuilder: (context, index) {
                                final request = _requests[index];
                                final busy = _processing.contains(request.requestId);
                                final dateLabel = request.requestedAt?.toLocal().toString()
                                        ?? 'Date pending';
                                return Card(
                                  color: Colors.white,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'PKR ${(request.amountMinor / 100).toStringAsFixed(2)}',
                                          style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.bold,
                                            color: humPink,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text('User ID: ${request.userId}'),
                                        Text('Method: ${request.paymentMethod}'),
                                        Text('Requested: $dateLabel'),
                                        const SizedBox(height: 10),
                                        _payoutDetails(request),
                                        const SizedBox(height: 14),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton(
                                                onPressed: busy ? null : () => _reject(request),
                                                child: const Text('Reject'),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: ElevatedButton(
                                                onPressed: busy ? null : () => _approve(request),
                                                child: busy
                                                    ? const SizedBox(
                                                        width: 18, height: 18,
                                                        child: CircularProgressIndicator(strokeWidth: 2),
                                                      )
                                                    : const Text('Approve'),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
    );
  }
}
