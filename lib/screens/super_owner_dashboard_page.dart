import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import '../services/hum_live_super_owner_api.dart';
import 'withdrawal_approval_page.dart';
import 'premium_appeal_review_page.dart';
import 'streamer_approval_page.dart';
import 'discover_moderation_page.dart';

class SuperOwnerDashboardPage extends StatefulWidget {
  const SuperOwnerDashboardPage({super.key});

  @override
  State<SuperOwnerDashboardPage> createState() => _SuperOwnerDashboardPageState();
}

class _SuperOwnerDashboardPageState extends State<SuperOwnerDashboardPage> {
  final HumLiveSuperOwnerApi _overviewApi = HumLiveSuperOwnerApi();
  bool _checkingAccess = true;
  bool _isSuperOwner = false;
  String? _accessError;
  Future<HumLiveSuperOwnerOverview>? _overviewFuture;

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
        _overviewFuture = allowed ? _overviewApi.fetchOverview() : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _checkingAccess = false;
        _isSuperOwner = false;
        _overviewFuture = null;
        _accessError = 'Could not verify Super Owner access. Please sign in again.';
      });
    }
  }

  void _refreshOverview() {
    if (!_isSuperOwner) {
      _verifySuperOwner();
      return;
    }
    setState(() {
      _overviewFuture = _overviewApi.fetchOverview();
    });
  }

  @override
  void dispose() {
    _overviewApi.close();
    super.dispose();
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
            tooltip: 'Refresh dashboard',
            onPressed: _refreshOverview,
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
        FutureBuilder<HumLiveSuperOwnerOverview>(
          future: _overviewFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator(color: humPink)),
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Platform overview is not available.',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text(
                      snapshot.error?.toString() ??
                          'Check the Worker URL and Super Owner server configuration.',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _refreshOverview,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Try again'),
                      ),
                    ),
                  ],
                ),
              );
            }
            final data = snapshot.data!;
            return Column(
              children: [
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.42,
                  children: [
                    _OverviewCard(title: 'Registered Users', value: data.users.toString(), icon: Icons.people),
                    _OverviewCard(title: 'Agencies', value: data.agencies.toString(), icon: Icons.business),
                    _OverviewCard(title: 'Agency Memberships', value: data.agencyMembers.toString(), icon: Icons.groups),
                    _OverviewCard(title: 'Wallet Accounts', value: data.wallets.toString(), icon: Icons.account_balance_wallet),
                    _OverviewCard(title: 'Super Owner Revenue', value: 'PKR ${(data.superOwnerRevenueMinor / 100).toStringAsFixed(2)}', icon: Icons.workspace_premium),
                    _OverviewCard(title: 'Application Fund', value: 'PKR ${(data.applicationFundBalanceMinor / 100).toStringAsFixed(2)}', icon: Icons.savings),
                    _OverviewCard(title: 'Revenue Ledger', value: data.revenueLedgerEntries.toString(), icon: Icons.receipt_long),
                    _OverviewCard(title: 'Live Room Records', value: data.liveRoomRecords.toString(), icon: Icons.live_tv),
                    _OverviewCard(title: 'Withdrawal Requests', value: data.withdrawalRequests.toString(), icon: Icons.payments),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('Updated: ${data.generatedAt.toLocal()}', style: const TextStyle(color: Colors.black54, fontSize: 11)),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        const Text('Super Owner Controls',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_user_outlined, color: humPink),
            title: const Text('Streamer Approval', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Approve or revoke streamer access using numeric User ID'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StreamerApprovalPage())),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.photo_library_outlined, color: humPink),
            title: const Text('Discover Upload Review',
                style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Privately review submitted photos and videos before publishing'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const DiscoverModerationPage())),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.fact_check_outlined, color: humPink),
            title: const Text('Premium Technical Appeals',
                style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Review host reports and record audited decisions'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const PremiumAppealReviewPage())),
          ),
        ),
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
            'SECURITY NOTICE\n'
            'Overview counts are read server-side only after Firebase verifies the Super Owner custom claim and approved account UID. '
            'These are record counts, not proof of active users, available funds, or completed payouts. '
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: humPink.withOpacity(0.12)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.045), blurRadius: 9, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: humLightPink, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: humPink, size: 22),
          ),
          const SizedBox(height: 8),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black87)),
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
