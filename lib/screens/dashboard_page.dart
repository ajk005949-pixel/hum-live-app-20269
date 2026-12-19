import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../main.dart';
import 'wallet_page.dart';
import 'streamer_dashboard_page.dart';
import 'agency_dashboard_page.dart';
import 'super_owner_dashboard_page.dart';

class DashboardPage extends StatefulWidget {
  final String role;
  const DashboardPage({super.key, required this.role});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool _checking = true;
  String _verifiedRole = 'User';

  @override
  void initState() {
    super.initState();
    _verifyRole();
  }

  Future<void> _verifyRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _checking = false);
      return;
    }
    try {
      final token = await user.getIdTokenResult(true);
      final claim = (token.claims?['role'] ?? 'User').toString().trim();
      const allowed = {'Super Owner', 'Agency Owner', 'Streamer', 'User'};
      if (!mounted) return;
      setState(() {
        _verifiedRole = allowed.contains(claim) ? claim : 'User';
        _checking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _verifiedRole = 'User';
        _checking = false;
      });
    }
  }

  void _open(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  Widget _dashboardTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: Icon(icon, color: humPink, size: 28),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 15),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roleMismatch = widget.role != _verifiedRole;
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Dashboard',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: humLightPink,
        elevation: 0,
        iconTheme: const IconThemeData(color: humPink),
      ),
      body: _checking
          ? const Center(child: CircularProgressIndicator(color: humPink))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [humPink, Color(0xFFE878AD)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.dashboard, color: Colors.white, size: 34),
                      const SizedBox(height: 10),
                      const Text('HUM LIVE DASHBOARD',
                          style: TextStyle(color: Colors.white,
                              fontSize: 19, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 5),
                      Text('Account role: $_verifiedRole',
                          style: const TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                if (roleMismatch)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Your access role was refreshed from the secure account claim.',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),
                const Text('My Account',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                _dashboardTile(
                  icon: Icons.account_balance_wallet,
                  title: 'Wallet & Coins',
                  subtitle: 'View coin balance, earnings, recharge and withdrawals',
                  onTap: () => _open(const WalletPage()),
                ),
                if (_verifiedRole == 'Super Owner') ...[
                  const SizedBox(height: 10),
                  const Text('Platform Management',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  _dashboardTile(
                    icon: Icons.admin_panel_settings,
                    title: 'Super Owner Dashboard',
                    subtitle: 'Platform-wide overview and controls',
                    onTap: () => _open(const SuperOwnerDashboardPage()),
                  ),
                  _dashboardTile(
                    icon: Icons.business,
                    title: 'Agency Owner Dashboard',
                    subtitle: 'Agency overview and authorized streamer records',
                    onTap: () => _open(const AgencyDashboardPage()),
                  ),
                  _dashboardTile(
                    icon: Icons.video_camera_front,
                    title: 'Streamer Dashboard',
                    subtitle: 'Streamer activity and verified earnings',
                    onTap: () => _open(const StreamerDashboardPage()),
                  ),
                ] else if (_verifiedRole == 'Agency Owner') ...[
                  _dashboardTile(
                    icon: Icons.business,
                    title: 'Agency Dashboard',
                    subtitle: 'Your agency and its assigned streamers only',
                    onTap: () => _open(const AgencyDashboardPage()),
                  ),
                  _dashboardTile(
                    icon: Icons.video_camera_front,
                    title: 'My Streamer Dashboard',
                    subtitle: 'Your own streaming activity',
                    onTap: () => _open(const StreamerDashboardPage()),
                  ),
                ] else if (_verifiedRole == 'Streamer') ...[
                  _dashboardTile(
                    icon: Icons.video_camera_front,
                    title: 'Streamer Dashboard',
                    subtitle: 'Your own streaming activity and verified earnings',
                    onTap: () => _open(const StreamerDashboardPage()),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Your personal account dashboard is ready. Your wallet and account activity will appear here as secure services are connected.',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
