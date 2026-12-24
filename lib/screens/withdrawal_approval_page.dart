import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../main.dart';

class WithdrawalApprovalPage extends StatefulWidget {
  const WithdrawalApprovalPage({super.key});

  @override
  State<WithdrawalApprovalPage> createState() =>
      _WithdrawalApprovalPageState();
}

class _WithdrawalApprovalPageState extends State<WithdrawalApprovalPage> {
  bool _checkingAccess = true;
  bool _isSuperOwner = false;
  String? _accessError;

  @override
  void initState() {
    super.initState();
    _verifySuperOwner();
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
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _checkingAccess = false;
        _accessError = 'Could not verify Super Owner access. Please try again.';
      });
    }
  }

  Future<void> _reject(String requestId) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reject withdrawal'),
        content: TextField(
          controller: controller,
          maxLines: 3,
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
    await _processRequest(requestId, 'rejected', reason.trim());
  }

  Future<void> _approve(String requestId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Approve withdrawal?'),
        content: const Text(
          'This records Super Owner approval and sends the request to the payout stage. It does not transfer money or mark the request as paid.',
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
    if (confirmed == true) {
      await _processRequest(requestId, 'approved', '');
    }
  }

  Future<void> _processRequest(
    String requestId,
    String status,
    String note,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !_isSuperOwner) return;
    try {
      final ref = FirebaseFirestore.instance
          .collection('withdrawal_requests')
          .doc(requestId);
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);
        if (!snapshot.exists) throw StateError('Request no longer exists.');
        final data = snapshot.data() ?? <String, dynamic>{};
        if (data['status'] != 'pending') {
          throw StateError('This request has already been processed.');
        }
        transaction.update(ref, {
          'status': status,
          'adminNote': note,
          'processedAt': FieldValue.serverTimestamp(),
          'processedBy': user.uid,
        });
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(status == 'approved'
            ? 'Approved. Payout is still awaiting payment processing.'
            : 'Request rejected.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update request: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Withdrawal Approvals'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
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
              : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('withdrawal_requests')
                      .where('status', isEqualTo: 'pending')
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Unable to load requests. Confirm Firestore rules are deployed and the Super Owner custom claim is configured.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(color: humPink),
                      );
                    }
                    final docs = [...?snapshot.data?.docs];
                    docs.sort((a, b) {
                      final aTime = a.data()['requestedAt'];
                      final bTime = b.data()['requestedAt'];
                      if (aTime is Timestamp && bTime is Timestamp) {
                        return bTime.compareTo(aTime);
                      }
                      return 0;
                    });
                    if (docs.isEmpty) {
                      return const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.inbox_outlined, size: 54, color: humPink),
                            SizedBox(height: 12),
                            Text('No pending withdrawal requests.'),
                          ],
                        ),
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: docs.length,
                      itemBuilder: (context, index) {
                        final doc = docs[index];
                        final data = doc.data();
                        final amount = (data['amount'] as num?)?.toDouble() ?? 0;
                        final requestedAt = data['requestedAt'];
                        final dateLabel = requestedAt is Timestamp
                            ? requestedAt.toDate().toLocal().toString()
                            : 'Date pending';
                        return Card(
                          color: Colors.white,
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('PKR ${amount.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: humPink,
                                    )),
                                const SizedBox(height: 8),
                                Text('User ID: ${data['userId'] ?? 'Unknown'}'),
                                Text('Method: ${data['paymentMethod'] ?? 'Unknown'}'),
                                Text('Requested: $dateLabel'),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () => _reject(doc.id),
                                        child: const Text('Reject'),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: () => _approve(doc.id),
                                        child: const Text('Approve'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
    );
  }
}
