import 'package:flutter/material.dart';

import '../main.dart';
import 'withdrawal_approval_page.dart';

class SuperOwnerDashboardPage extends StatelessWidget {
  const SuperOwnerDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controls = <_PlatformControl>[
      const _PlatformControl(
        'User Management',
        'Available after secure user administration integration',
        Icons.people,
      ),
      const _PlatformControl(
        'Agency Management',
        'Super Owner-controlled agency records and permissions',
        Icons.business,
      ),
      const _PlatformControl(
        'Live Room Management',
        'Verified live-room monitoring is not connected yet',
        Icons.live_tv,
      ),
      const _PlatformControl(
        'Gift Management',
        'Gift catalogue administration backend is not connected',
        Icons.card_giftcard,
      ),
      const _PlatformControl(
        'Reports and Security',
        'Verified reporting and audit-log integration is pending',
        Icons.security,
      ),
    ];

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Super Owner Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: ListView(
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
                Text(
                  'HUM LIVE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'SUPER OWNER CONTROL CENTER',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    letterSpacing: 1.2,
                  ),
                ),
                SizedBox(height: 12),
                Text(
                  'Exclusive Platform Authority',
                  style: TextStyle(
                    color: humGold,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Platform Overview',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.5,
            children: const [
              _OverviewCard('Total Users', 'Not connected', Icons.people),
              _OverviewCard('Agencies', 'Not connected', Icons.business),
              _OverviewCard('Live Rooms', 'Not connected', Icons.live_tv),
              _OverviewCard(
                'Platform Coins',
                'Not connected',
                Icons.monetization_on,
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Text(
            'Platform Controls',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          ...controls.map(
            (item) => Card(
              margin: const EdgeInsets.only(bottom: 9),
              child: ListTile(
                leading: Icon(item.icon, color: Colors.black38),
                title: Text(
                  item.title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(item.subtitle),
                trailing: const Icon(Icons.lock_outline, color: Colors.black38),
                enabled: false,
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 9),
            child: ListTile(
              leading: const Icon(
                Icons.account_balance_wallet,
                color: humPink,
              ),
              title: const Text(
                'Wallet and Withdrawals',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('Open withdrawal approval records'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const WithdrawalApprovalPage(),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Global Settings',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Card(
            child: ListTile(
              leading: Icon(Icons.settings, color: Colors.black38),
              title: Text('Platform-wide settings are locked'),
              subtitle: Text(
                'These controls will be enabled only after secure backend '
                'authorization and persistent settings storage are connected. '
                'No local-only switches are presented as live controls.',
              ),
              trailing: Icon(Icons.lock_outline, color: Colors.black38),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: const Text(
              'SECURITY NOTICE\n'
              'Only the account with the verified Super Owner custom claim '
              'may control platform-wide settings and permissions. This '
              'dashboard does not grant privileges based on profile text or '
              'local UI state. Backend authorization and audit logging are '
              'required for every administrative change.',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformControl {
  final String title;
  final String subtitle;
  final IconData icon;

  const _PlatformControl(this.title, this.subtitle, this.icon);
}

class _OverviewCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _OverviewCard(this.title, this.value, this.icon);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 6),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: humPink, size: 26),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          Text(title, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
