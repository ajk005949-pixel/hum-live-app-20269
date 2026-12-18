import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class GuestSeatPanel extends StatefulWidget {
  final String roomId;
  final bool isHost;
  final VoidCallback? onGuestAccepted;
  const GuestSeatPanel({super.key, required this.roomId, required this.isHost, this.onGuestAccepted});
  @override
  State<GuestSeatPanel> createState() => _GuestSeatPanelState();
}

class _GuestSeatPanelState extends State<GuestSeatPanel> {
  static const _apiBase = String.fromEnvironment('AGORA_TOKEN_SERVER_URL');
  final _guestUid = TextEditingController();
  int _selectedSeat = 1;
  bool _busy = false;

  String get _baseUrl {
    var value = _apiBase.trim();
    while (value.endsWith('/')) { value = value.substring(0, value.length - 1); }
    return value;
  }

  Future<Map<String, dynamic>> _request(String route, {Map<String, dynamic>? body, bool get = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Please sign in again.');
    final token = await user.getIdToken(true);
    if (token == null) throw Exception('Please sign in again.');
    if (_baseUrl.isEmpty) throw Exception('Live server is not configured.');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final uri = Uri.parse(_baseUrl + route);
      final request = get ? await client.getUrl(uri) : await client.postUrl(uri);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ' + token);
      if (!get) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body ?? <String, dynamic>{}));
      }
      final response = await request.close().timeout(const Duration(seconds: 25));
      final raw = await response.transform(utf8.decoder).join();
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) throw Exception('Invalid server response.');
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception((data['error'] ?? 'Guest seat action failed.').toString());
      }
      return data;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite() async {
    final guestUid = _guestUid.text.trim();
    if (guestUid.isEmpty) throw Exception('Enter the guest user ID.');
    await _request('/api/live-room/guest/invite', body: {
      'roomId': widget.roomId, 'guestUid': guestUid, 'seatNumber': _selectedSeat,
    });
    _guestUid.clear();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Invitation sent for seat ' + _selectedSeat.toString())),
    );
  }

  Future<List<Map<String, dynamic>>> _loadInvitations() async {
    final data = await _request('/api/live-room/guest/invitations?roomId=' + Uri.encodeQueryComponent(widget.roomId), get: true);
    final rows = data['invitations'];
    if (rows is! List) return [];
    return rows.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _respond(String invitationId, bool accept) async {
    await _request('/api/live-room/guest/respond', body: {
      'roomId': widget.roomId, 'invitationId': invitationId, 'accept': accept,
    });
    if (accept) widget.onGuestAccepted?.call();
  }

  Future<void> _remove(int seat) async {
    await _request('/api/live-room/guest/remove', body: {
      'roomId': widget.roomId, 'seatNumber': seat,
    });
  }

  @override
  void dispose() { _guestUid.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('live_rooms').doc(widget.roomId).snapshots(),
      builder: (context, roomSnapshot) {
        final rawSeats = roomSnapshot.data?.data()?['seats'];
        final seats = rawSeats is Map ? rawSeats : <String, dynamic>{};
        return Container(
          margin: const EdgeInsets.all(10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF202020), borderRadius: BorderRadius.circular(14)),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('6 Guest Seats', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...List.generate(6, (index) {
                final number = index + 1;
                final value = seats['seat' + number.toString()];
                final seat = value is Map ? value : <String, dynamic>{};
                final uid = seat['uid']?.toString();
                final name = seat['name']?.toString() ?? '';
                return ListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text(number.toString())),
                  title: Text(uid == null || uid.isEmpty ? 'Seat ' + number.toString() + ' — Empty' : (name.isEmpty ? uid : name), style: const TextStyle(color: Colors.white)),
                  subtitle: uid == null || uid.isEmpty ? null : Text(uid, style: const TextStyle(color: Colors.white54)),
                  trailing: widget.isHost && uid != null && uid.isNotEmpty
                    ? IconButton(onPressed: _busy ? null : () => _run(() => _remove(number)), icon: const Icon(Icons.person_remove, color: Colors.redAccent))
                    : null,
                );
              }),
              if (widget.isHost) ...[
                const Divider(color: Colors.white24),
                TextField(controller: _guestUid, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Guest User ID', labelStyle: TextStyle(color: Colors.white70), hintText: 'Enter the user ID to invite')),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: _selectedSeat, dropdownColor: const Color(0xFF303030), style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Choose seat', labelStyle: TextStyle(color: Colors.white70)),
                  items: List.generate(6, (i) => DropdownMenuItem(value: i + 1, child: Text('Seat ' + (i + 1).toString()))),
                  onChanged: _busy ? null : (value) { if (value != null) setState(() => _selectedSeat = value); },
                ),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : () => _run(_invite), child: Text(_busy ? 'Please wait…' : 'Invite Guest to Seat'))),
              ] else
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _loadInvitations(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()));
                    if (snapshot.hasError) return Text('Could not load invitations: ' + snapshot.error.toString(), style: const TextStyle(color: Colors.white70));
                    final pending = snapshot.data ?? [];
                    if (pending.isEmpty) return const Text('No pending guest invitations.', style: TextStyle(color: Colors.white70));
                    return Column(children: pending.map((item) {
                      final id = item['id']?.toString() ?? '';
                      final seat = item['seatNumber']?.toString() ?? '?';
                      return ListTile(contentPadding: EdgeInsets.zero, title: Text('Host invited you to guest seat ' + seat, style: const TextStyle(color: Colors.white)), trailing: Wrap(spacing: 4, children: [
                        IconButton(onPressed: _busy ? null : () => _run(() => _respond(id, false)), icon: const Icon(Icons.close, color: Colors.redAccent)),
                        IconButton(onPressed: _busy ? null : () => _run(() => _respond(id, true)), icon: const Icon(Icons.check_circle, color: Colors.greenAccent)),
                      ]));
                    }).toList());
                  },
                ),
            ]),
          ),
        );
      },
    );
  }
}
