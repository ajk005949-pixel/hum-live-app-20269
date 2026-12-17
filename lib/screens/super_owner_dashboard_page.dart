

import 'package:flutter/material.dart';
import '../main.dart';
import 'withdrawal_approval_page.dart';

class SuperOwnerDashboardPage extends StatefulWidget {
  const SuperOwnerDashboardPage({super.key});

  @override
  State<SuperOwnerDashboardPage> createState() =>
      _SuperOwnerDashboardPageState();
}

class _SuperOwnerDashboardPageState
    extends State<SuperOwnerDashboardPage> {
  bool maintenanceMode = false;
  bool newRegistrations = true;
  bool liveStreamingEnabled = true;
  bool giftsEnabled = true;
  bool agencyCreationEnabled = true;

  final List<Map<String, dynamic>> controls = [
    {
      'title': 'User Management',
      'subtitle': 'Manage platform users',
      'icon': Icons.people,
    },
    {
      'title': 'Agency Management',
      'subtitle': 'Manage agencies and permissions',
      'icon': Icons.business,
    },
    {
      'title': 'Live Room Management',
      'subtitle': 'Monitor live rooms',
      'icon': Icons.live_tv,
    },
    {
      'title': 'Gift Management',
      'subtitle': 'Manage gifts and coin prices',
      'icon': Icons.card_giftcard,
    },
    {
      'title': 'Wallet and Withdrawals',
      'subtitle': 'Review financial activity',
      'icon': Icons.account_balance_wallet,
    },
    {
      'title': 'Reports and Security',
      'subtitle': 'Reports, safety and audit logs',
      'icon': Icons.security,
    },
  ];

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
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                  Icon(
                    Icons.workspace_premium,
                    color: humGold,
                    size: 42,
                  ),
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
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),

            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.5,
              children: [
                _statCard('Total Users', 'Demo', Icons.people),
                _statCard('Agencies', 'Demo', Icons.business),
                _statCard('Live Rooms', 'Demo', Icons.live_tv),
                _statCard('Platform Coins', 'Demo', Icons.monetization_on),
              ],
            ),

            const SizedBox(height: 24),

            const Text(
              'Platform Controls',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),

            ...controls.map((item) {
              return Card(
                margin: const EdgeInsets.only(bottom: 9),
                child: ListTile(
                  leading: Icon(
                    item['icon'] as IconData,
                    color: humPink,
                  ),
                  title: Text(
                    item['title'] as String,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(item['subtitle'] as String),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    if (item['title'] == 'Wallet and Withdrawals') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WithdrawalApprovalPage(),
                        ),
                      );
                    } else {
                      _showMessage(
                        '${item['title']} - Demo section',
                      );
                    }
                  },
                ),
              );
            }),

            const SizedBox(height: 22),

            const Text(
              'Global Settings',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),

            _switchTile(
              'Maintenance Mode',
              'Temporarily restrict platform access',
              maintenanceMode,
              (value) => setState(() => maintenanceMode = value),
            ),

            _switchTile(
              'New Registrations',
              'Allow new users to register',
              newRegistrations,
              (value) => setState(() => newRegistrations = value),
            ),

            _switchTile(
              'Live Streaming',
              'Enable or disable live streaming',
              liveStreamingEnabled,
              (value) => setState(() => liveStreamingEnabled = value),
            ),

            _switchTile(
              'Gifts and Coins',
              'Enable or disable gifts',
              giftsEnabled,
              (value) => setState(() => giftsEnabled = value),
            ),

            _switchTile(
              'Agency Creation',
              'Allow new agency requests',
              agencyCreationEnabled,
              (value) => setState(
                () => agencyCreationEnabled = value,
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
                'Only the verified Super Owner may control '
                'platform-wide settings and permissions. '
                'Agency Owners can access only permissions '
                'explicitly granted to their own agency. '
                'All changes must be verified by the secure backend.',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard(String title, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 6,
          ),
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
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(title, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  Widget _switchTile(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: SwitchListTile(
        activeThumbColor: humPink,
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(subtitle),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
