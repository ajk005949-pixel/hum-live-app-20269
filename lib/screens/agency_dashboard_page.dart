import 'package:flutter/material.dart';

import '../main.dart';

/// Agency dashboard intentionally shows no invented member or revenue data.
/// Agency records must come from a trusted Super Owner-managed backend before
/// this screen can display operational information or offer management actions.
class AgencyDashboardPage extends StatelessWidget {
  const AgencyDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Agency Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: humPink,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [humPink, humGold]),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.business, color: Colors.white, size: 38),
                SizedBox(height: 12),
                Text(
                  'HUM LIVE Agency',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Agency Owner Dashboard',
                  style: TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Agency Overview',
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
              _StatusCard('Total Members', 'Not connected', Icons.people),
              _StatusCard('Active Streamers', 'Not connected', Icons.videocam),
              _StatusCard(
                'Pending Requests',
                'Not connected',
                Icons.pending_actions,
              ),
              _StatusCard(
                'Agency Earnings',
                'Not connected',
                Icons.account_balance_wallet,
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Text(
            'Agency Members',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Icon(Icons.people_outline, size: 34, color: humPink),
                  const SizedBox(height: 8),
                  const Text(
                    'Member records are not connected yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'No sample names or invented member counts are shown.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Agency Management',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const _UnavailableAction(
            icon: Icons.person_add,
            title: 'Member Requests',
            subtitle: 'Available after secure agency membership integration',
          ),
          const _UnavailableAction(
            icon: Icons.videocam,
            title: 'Streamer Management',
            subtitle: 'Available after verified member records are connected',
          ),
          const _UnavailableAction(
            icon: Icons.bar_chart,
            title: 'Earnings and Reports',
            subtitle: 'Available after verified revenue ledger integration',
          ),
          const _UnavailableAction(
            icon: Icons.settings,
            title: 'Agency Settings',
            subtitle: 'Agency profile changes require Super Owner backend approval',
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: const Text(
              'SECURITY NOTICE\n'
              'Agency membership, activation, owner assignment and revenue '
              'eligibility must be controlled by the verified Super Owner '
              'through the trusted backend. This screen does not approve '
              'members or change financial records.',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _StatusCard(this.title, this.value, this.icon);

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

class _UnavailableAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _UnavailableAction({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        leading: Icon(icon, color: Colors.black38),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.lock_outline, color: Colors.black38),
        enabled: false,
      ),
    );
  }
}
