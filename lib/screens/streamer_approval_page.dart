import 'package:flutter/material.dart';
import '../main.dart';
import '../services/hum_live_streamer_admin_api.dart';

class StreamerApprovalPage extends StatefulWidget {
  const StreamerApprovalPage({super.key});
  @override
  State<StreamerApprovalPage> createState() => _StreamerApprovalPageState();
}

class _StreamerApprovalPageState extends State<StreamerApprovalPage> {
  final _api = HumLiveStreamerAdminApi();
  final _idController = TextEditingController();
  HumLiveStreamerAdminUser? _user;
  bool _loading = false;
  String? _message;

  @override
  void dispose() { _idController.dispose(); _api.close(); super.dispose(); }

  Future<void> _lookup() async {
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _message = null; _user = null; });
    try {
      final user = await _api.lookupById(_idController.text.trim());
      if (!mounted) return;
      setState(() { _user = user; if (user.role != 'User') _message = 'Only a normal User account can be approved as a Streamer.'; });
    } catch (error) { if (mounted) setState(() => _message = error.toString().replaceFirst('StateError: ', '')); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _setApproval(bool approved) async {
    final user = _user;
    if (user == null || user.role != 'User' || _loading) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(approved ? 'Approve Streamer?' : 'Revoke Streamer access?'),
        content: Text(approved ? 'This User will receive access to their Streamer Dashboard.' : 'This User will lose access to the Streamer Dashboard. Their app role remains User.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: Text(approved ? 'Approve' : 'Revoke'))],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() { _loading = true; _message = null; });
    try {
      final value = await _api.setStreamerCapability(targetUid: user.targetUid, approved: approved);
      if (!mounted) return;
      setState(() { _user = HumLiveStreamerAdminUser(userId: user.userId, targetUid: user.targetUid, name: user.name, role: user.role, isStreamer: value); _message = value ? 'Streamer capability approved and audit recorded.' : 'Streamer capability revoked and audit recorded.'; });
    } catch (error) { if (mounted) setState(() => _message = error.toString().replaceFirst('StateError: ', '')); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(title: const Text('Streamer Approval'), backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Find a User by their immutable 9-digit HUM LIVE User ID.', style: TextStyle(color: Colors.black54)),
        const SizedBox(height: 12),
        TextField(controller: _idController, keyboardType: TextInputType.number, maxLength: 9, decoration: const InputDecoration(labelText: 'Numeric User ID', prefixIcon: Icon(Icons.person_search), counterText: '9 digits')),
        const SizedBox(height: 8),
        SizedBox(height: 48, child: ElevatedButton.icon(onPressed: _loading ? null : _lookup, icon: const Icon(Icons.search), label: const Text('Search User'))),
        if (_loading) const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: humPink))),
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_message!, style: const TextStyle(color: Colors.black87))),
        if (user != null) Card(margin: const EdgeInsets.only(top: 18), child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(user.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('User ID: ${user.userId}'),
          Text('App role: ${user.role}'),
          Text('Streamer capability: ${user.isStreamer ? 'Approved' : 'Not approved'}'),
          const SizedBox(height: 14),
          if (user.role != 'User') const Text('Only accounts with the User role can be approved.', style: TextStyle(color: Colors.red)),
          if (user.role == 'User') Row(children: [
            Expanded(child: OutlinedButton(onPressed: _loading || user.isStreamer ? null : () => _setApproval(true), child: const Text('Approve Streamer'))),
            const SizedBox(width: 10),
            Expanded(child: ElevatedButton(onPressed: _loading || !user.isStreamer ? null : () => _setApproval(false), child: const Text('Revoke Access'))),
          ]),
        ]))),
        const SizedBox(height: 16),
        const Text('Every approval or revocation is verified by the server and written to an audit record. The app role remains User; Streamer is only a dashboard capability.', style: TextStyle(fontSize: 12, color: Colors.black54)),
      ]),
    );
  }
}