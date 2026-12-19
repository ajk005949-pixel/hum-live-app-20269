import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import '../services/hum_live_agency_api.dart';

class AgencyDashboardPage extends StatefulWidget {
  const AgencyDashboardPage({super.key});

  @override
  State<AgencyDashboardPage> createState() => _AgencyDashboardPageState();
}

class _AgencyDashboardPageState extends State<AgencyDashboardPage> {
  final HumLiveAgencyApi _api = HumLiveAgencyApi();
  bool _checkingAccess = true;
  bool _allowed = false;
  bool _isSuperOwner = false;
  int _portfolioPage = 0;
  String? _accessError;
  Future<HumLiveAgencyOverview>? _overviewFuture;
  Future<HumLiveAgencyStreamerPage>? _streamersFuture;
  int _streamersPage = 0;
  Future<HumLiveAgencyPortfolio>? _portfolioFuture;

  @override
  void initState() {
    super.initState();
    _verifyAccess();
  }

  Future<void> _verifyAccess() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw StateError('Please sign in again.');
      final token = await user.getIdTokenResult(true);
      final role = token.claims?['role'];
      final isSuperOwner = role == 'Super Owner';
      final allowed = role == 'Agency Owner' || isSuperOwner;
      if (!mounted) return;
      setState(() {
        _allowed = allowed;
        _isSuperOwner = isSuperOwner;
        _checkingAccess = false;
        _accessError = allowed
            ? null
            : 'Only verified Agency Owners and the Super Owner can open this dashboard.';
        _overviewFuture = allowed && !isSuperOwner ? _api.fetchOverview() : null;
        _streamersPage = 0;
        _streamersFuture = allowed && !isSuperOwner ? _api.fetchStreamers(page: 0) : null;
        _portfolioPage = 0;
        _portfolioFuture = isSuperOwner ? _api.fetchPortfolio(page: 0) : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _allowed = false;
        _checkingAccess = false;
        _overviewFuture = null;
        _streamersFuture = null;
        _accessError = 'Could not verify dashboard access. Please sign in again.';
      });
    }
  }

  void _refresh() {
    if (!_allowed) {
      _verifyAccess();
      return;
    }
    setState(() {
      if (_isSuperOwner) {
        _portfolioFuture = _api.fetchPortfolio(page: _portfolioPage);
      } else {
        _overviewFuture = _api.fetchOverview();
        _streamersFuture = _api.fetchStreamers(page: _streamersPage);
      }
    });
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Agency Dashboard',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: humPink,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _checkingAccess
          ? const Center(child: CircularProgressIndicator(color: humPink))
          : !_allowed
              ? _AccessDenied(message: _accessError ?? 'Access denied.')
              : _isSuperOwner
                  ? FutureBuilder<HumLiveAgencyPortfolio>(
                      future: _portfolioFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator(color: humPink));
                        }
                        if (snapshot.hasError || !snapshot.hasData) {
                          return _LoadError(
                            message: snapshot.error?.toString() ?? 'Agency portfolio is not available.',
                            onRetry: _refresh,
                          );
                        }
                        return _buildPortfolio(snapshot.data!);
                      },
                    )
                  : FutureBuilder<HumLiveAgencyOverview>(
                      future: _overviewFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator(color: humPink));
                        }
                        if (snapshot.hasError || !snapshot.hasData) {
                          return _LoadError(
                            message: snapshot.error?.toString() ?? 'Agency overview is not available.',
                            onRetry: _refresh,
                          );
                        }
                        return _buildOverview(snapshot.data!);
                      },
                    ),
    );
  }

  Widget _buildPortfolio(HumLiveAgencyPortfolio data) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [humPink, humGold]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.admin_panel_settings, color: Colors.white, size: 38),
              SizedBox(height: 12),
              Text('All Agencies', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
              Text('Super Owner verified portfolio', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        GridView.count(
          crossAxisCount: 2, shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.5,
          children: [
            _StatusCard('Total Agencies', data.totalAgencyCount.toString(), Icons.business),
            _StatusCard('Members on This Page', data.totalMembers.toString(), Icons.people),
            _StatusCard('Active on This Page', data.activeStreamers.toString(), Icons.videocam),
            _StatusCard('Pending on This Page', data.pendingRequests.toString(), Icons.pending_actions),
            _StatusCard('Earnings on This Page', 'PKR ${(data.earningsMinor / 100).toStringAsFixed(2)}', Icons.account_balance_wallet),
          ],
        ),
        if (data.truncated)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('Agency directory is paginated. Use the controls below to view the remaining agencies.', style: TextStyle(color: Colors.black54)),
          ),
        const SizedBox(height: 18),
        const Text('Agency Directory', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (data.agencies.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No agency records are available yet.')))
        else
          ...data.agencies.map((agency) => Card(
            child: ListTile(
              leading: const Icon(Icons.business, color: humPink),
              title: Text(agency.name),
              subtitle: Text('Members: ${agency.totalMembers} • Active: ${agency.activeStreamers} • Pending: ${agency.pendingRequests}'),
              trailing: Text('PKR ${(agency.earningsMinor / 100).toStringAsFixed(2)}'),
            ),
          )),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            OutlinedButton.icon(
              onPressed: data.page > 0
                  ? () {
                      setState(() {
                        _portfolioPage = data.page - 1;
                        _portfolioFuture = _api.fetchPortfolio(page: _portfolioPage);
                      });
                    }
                  : null,
              icon: const Icon(Icons.chevron_left),
              label: const Text('Previous'),
            ),
            Text('Page ${data.page + 1} of ${(data.totalAgencyCount / (data.pageSize == 0 ? 10 : data.pageSize)).ceil().clamp(1, 1001)}'),
            OutlinedButton.icon(
              onPressed: data.hasMore
                  ? () {
                      setState(() {
                        _portfolioPage = data.page + 1;
                        _portfolioFuture = _api.fetchPortfolio(page: _portfolioPage);
                      });
                    }
                  : null,
              icon: const Icon(Icons.chevron_right),
              label: const Text('Next'),
            ),
          ],
        ),
        Text('Updated: ${data.generatedAt.toLocal()}', style: const TextStyle(color: Colors.black54, fontSize: 11)),
      ],
    );
  }

  Widget _buildStreamerManagement() {
    return FutureBuilder<HumLiveAgencyStreamerPage>(
      future: _streamersFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(child: Padding(
            padding: EdgeInsets.all(18),
            child: Row(children: [
              SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: humPink)),
              SizedBox(width: 12), Expanded(child: Text('Loading agency streamers...')),
            ]),
          ));
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Card(child: ListTile(
            leading: const Icon(Icons.cloud_off, color: humPink),
            title: const Text('Streamer Management'),
            subtitle: Text(snapshot.error?.toString() ?? 'Streamer list is unavailable.'),
            trailing: IconButton(
              tooltip: 'Retry streamer list',
              onPressed: () => setState(() { _streamersFuture = _api.fetchStreamers(page: _streamersPage); }),
              icon: const Icon(Icons.refresh),
            ),
          ));
        }
        final data = snapshot.data!;
        return Card(
          margin: const EdgeInsets.only(bottom: 9),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.videocam, color: humPink),
                const SizedBox(width: 8),
                const Expanded(child: Text('Streamer Management', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                Text('${data.totalCount} total'),
              ]),
              const SizedBox(height: 8),
              if (data.members.isEmpty)
                const Text('No streamer membership records are assigned to this agency yet.')
              else
                ...data.members.map((member) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(member.userId, style: const TextStyle(fontSize: 12)),
                  subtitle: Text('Membership: ${member.status}'),
                  trailing: const Icon(Icons.lock_outline, size: 16, color: Colors.black38),
                )),
              if (data.totalCount > data.pageSize)
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  TextButton(
                    onPressed: data.page > 0 ? () => setState(() {
                      _streamersPage = data.page - 1;
                      _streamersFuture = _api.fetchStreamers(page: _streamersPage);
                    }) : null,
                    child: const Text('Previous'),
                  ),
                  Text('Page ${data.page + 1}'),
                  TextButton(
                    onPressed: data.hasMore ? () => setState(() {
                      _streamersPage = data.page + 1;
                      _streamersFuture = _api.fetchStreamers(page: _streamersPage);
                    }) : null,
                    child: const Text('Next'),
                  ),
                ]),
              const Text(
                'Read-only list. Membership approval, suspension and transfers remain Super Owner controlled.',
                style: TextStyle(color: Colors.black54, fontSize: 11),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildOverview(HumLiveAgencyOverview data) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [humPink, humGold]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.business, color: Colors.white, size: 38),
              const SizedBox(height: 12),
              Text(data.agencyName,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 5),
              const Text('Verified Agency Overview',
                  style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text('Agency Overview',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.5,
          children: [
            _StatusCard('Total Members', data.totalMembers.toString(),
                Icons.people),
            _StatusCard('Active Streamers', data.activeStreamers.toString(),
                Icons.videocam),
            _StatusCard('Pending Requests', data.pendingRequests.toString(),
                Icons.pending_actions),
            _StatusCard('Agency Earnings',
                'PKR ${(data.earningsMinor / 100).toStringAsFixed(2)}',
                Icons.account_balance_wallet),
          ],
        ),
        const SizedBox(height: 20),
        const Text('Agency Management',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        const _UnavailableAction(
          icon: Icons.person_add,
          title: 'Member Requests',
          subtitle: 'Request approval controls are not enabled yet',
        ),
        _buildStreamerManagement(),
        const _UnavailableAction(
          icon: Icons.bar_chart,
          title: 'Earnings and Reports',
          subtitle: 'Verified balance is shown; detailed statements are not connected yet',
        ),
        const _UnavailableAction(
          icon: Icons.settings,
          title: 'Agency Settings',
          subtitle: 'Agency ownership and settings remain Super Owner controlled',
        ),
        const SizedBox(height: 12),
        Text(
          'Updated: ${data.generatedAt.toLocal()}',
          style: const TextStyle(color: Colors.black54, fontSize: 11),
        ),
        const SizedBox(height: 12),
        const Text(
          'Security: figures are loaded from the trusted backend. Agency owners cannot choose another agency or change membership and revenue records from this screen.',
          style: TextStyle(color: Colors.black54, fontSize: 12),
        ),
      ],
    );
  }
}

class _AccessDenied extends StatelessWidget {
  final String message;
  const _AccessDenied({required this.message});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.lock_outline, size: 48, color: humPink),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
          ]),
        ),
      );
}

class _LoadError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _LoadError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off, size: 44, color: humPink),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ]),
        ),
      );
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
          Text(value,
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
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
  Widget build(BuildContext context) => Card(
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
