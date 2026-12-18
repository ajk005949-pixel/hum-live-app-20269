import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import 'withdrawal_approval_page.dart';

class SuperOwnerDashboardPage extends StatefulWidget {
  const SuperOwnerDashboardPage({super.key});

  @override
  State<SuperOwnerDashboardPage> createState() => _SuperOwnerDashboardPageState();
}

class _SuperOwnerDashboardPageState extends State<SuperOwnerDashboardPage> {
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
      final allowed = token.claims?['role'] == 'Super Owner';
      if (!mounted) return;
      setState(() {
        _isSuperOwner = allowed;
        _checkingAccess = false;
        _accessError = allowed
            ? null
            : 'Only the verified Super Owner account can open this dashboard.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _checkingAccess = false;
        _isSuperOwner = false;
        _accessError = 'Could not verify Super Owner access. Please sign in again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Super Owner Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh access',
            onPressed: _verifySuperOwner,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _checkingAccess
          ? const Center(child: CircularProgressIndicator(color: humPink))
          : !_isSuperOwner
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline, size: 48, color: humPink),
                        const SizedBox(height: 12),
                        Text(_accessError ?? 'Access denied.',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _verifySuperOwner,
                          child: const Text('Verify again'),
                        ),
                      ],
                    ),
                  ),
                )
              : _buildDashboard(),
    );
  }

  Widget _buildDashboard() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Colors.black, humPink, humGold],
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.workspace_premium, color: humGold, size: 42),
              SizedBox(height: 12),
              Text('HUM LIVE',
                  style: TextStyle(color: Colors.white, fontSize: 27,
                      fontWeight: FontWeight.bold)),
              Text('SUPER OWNER CONTROL CENTER',
                  style: TextStyle(color: Colors.white, fontSize: 12,
                      letterSpacing: 1.2)),
              SizedBox(height: 12),
              Text('Exclusive Platform Authority',
                  style: TextStyle(color: humGold, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text('Live Platform Overview',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('live_rooms')
              .where('status', isEqualTo: 'live').snapshots(),
          builder: (context, snapshot) => _OverviewCard(
            title: 'Active Live Rooms',
            value: snapshot.hasError ? 'Unavailable'
                : snapshot.hasData ? snapshot.data!.docs.length.toString()
                : 'Loading…',
            icon: Icons.live_tv,
          ),
        ),
        const SizedBox(height: 10),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('withdrawal_requests')
              .where('status', isEqualTo: 'pending').snapshots(),
          builder: (context, snapshot) => _OverviewCard(
            title: 'Pending Withdrawals',
            value: snapshot.hasError ? 'Unavailable'
                : snapshot.hasData ? snapshot.data!.docs.length.toString()
                : 'Loading…',
            icon: Icons.account_balance_wallet,
          ),
        ),
        const SizedBox(height: 24),
        const Text('Super Owner Controls',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.account_balance_wallet, color: humPink),
            title: const Text('Wallet and Withdrawals',
                style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Review and approve or reject withdrawal requests'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const WithdrawalApprovalPage())),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange.shade200),
          ),
          child: const Text(
            'SECURITY NOTICE\\n'
            'This dashboard is shown only after Firebase verifies the Super Owner custom claim. '
            'Live room and withdrawal totals are read from Firestore. User, agency, '
            'coin-ledger, payment and global-setting controls remain unavailable until '
            'their secure backend operations and audit logging are implemented. '
            'Withdrawal approval records approval only; it does not send a payout.',
            style: TextStyle(fontSize: 13),
          ),
        ),
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _OverviewCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 6),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: humPink, size: 28),
          const SizedBox(width: 12),
          Expanded(child: Text(title,
              style: const TextStyle(fontWeight: FontWeight.w600))),
          Text(value,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
