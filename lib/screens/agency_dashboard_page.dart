
import 'package:flutter/material.dart';
import '../main.dart';

class AgencyDashboardPage extends StatefulWidget {
  const AgencyDashboardPage({super.key});

  @override
  State<AgencyDashboardPage> createState() =>
      _AgencyDashboardPageState();
}

class _AgencyDashboardPageState extends State<AgencyDashboardPage> {
  int totalMembers = 25;
  int totalStreamers = 12;
  int pendingRequests = 4;

  final List<Map<String, String>> members = [
    {'name': 'Ali Khan', 'id': 'HUM1001', 'status': 'Streamer'},
    {'name': 'Ahmed Raza', 'id': 'HUM1002', 'status': 'User'},
    {'name': 'Sara Noor', 'id': 'HUM1003', 'status': 'Streamer'},
    {'name': 'Usman Ali', 'id': 'HUM1004', 'status': 'User'},
  ];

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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [humPink, humGold],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.business,
                    color: Colors.white,
                    size: 38,
                  ),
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
                _statCard(
                  'Total Members',
                  totalMembers.toString(),
                  Icons.people,
                ),
                _statCard(
                  'Streamers',
                  totalStreamers.toString(),
                  Icons.videocam,
                ),
                _statCard(
                  'Pending Requests',
                  pendingRequests.toString(),
                  Icons.pending_actions,
                ),
                _statCard(
                  'Agency Earnings',
                  'Demo',
                  Icons.account_balance_wallet,
                ),
              ],
            ),

            const SizedBox(height: 24),

            const Text(
              'Agency Members',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),

            ...members.map((member) {
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: humPink,
                    child: Text(
                      member['name']![0],
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  title: Text(
                    member['name']!,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    '${member['id']} • ${member['status']}',
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios,
                    size: 16,
                  ),
                ),
              );
            }),

            const SizedBox(height: 20),

            const Text(
              'Agency Management',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),

            _actionTile(
              Icons.person_add,
              'Member Requests',
              'View and manage requests',
              () {
                _showMessage('Request management demo');
              },
            ),

            _actionTile(
              Icons.videocam,
              'Streamer Management',
              'View agency streamers',
              () {
                _showMessage('Streamer management demo');
              },
            ),

            _actionTile(
              Icons.bar_chart,
              'Earnings and Reports',
              'View agency performance',
              () {
                _showMessage('Reports demo');
              },
            ),

            _actionTile(
              Icons.settings,
              'Agency Settings',
              'Manage agency information',
              () {
                _showMessage('Agency settings demo');
              },
            ),

            const SizedBox(height: 20),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: const Text(
                'Note: This is a demo dashboard. '
                'Agency permissions and financial records '
                'will be controlled by the Super Owner and '
                'verified through the secure backend.',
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
          Text(
            title,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _actionTile(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon, color: humPink),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: onTap,
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
