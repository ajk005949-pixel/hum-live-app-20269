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

  Future<Map<String, dynamic>> _post(String route, Map<String, dynamic> body) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Please sign in again.');
    final token = await user.getIdToken(true);
    if (token == null) throw Exception('Please sign in again.');
    final base = _apiBase.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw Exception('Live server is not configured.');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.postUrl(Uri.parse('$base$route'));
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..contentType = ContentType.json;
      request.write(jsonEncode(body));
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
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite() async {
    final uid = _guestUid.text.trim();
    if (uid.isEmpty) throw Exception('Enter the guest user ID.');
    await _post('/api/live-room/guest/invite', {
      'roomId': widget.roomId, 'guestUid': uid, 'seatNumber': _selectedSeat,
    });
    _guestUid.clear();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Invitation sent for seat $_selectedSeat.')),
    );
  }

  Future<List<Map<String, dynamic>>> _loadInvitations() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return [];
    final token = await user.getIdToken(true);
    if (token == null) throw Exception('Please sign in again.');
    final base = _apiBase.trim().replaceFirst(RegExp(r'/+
    await _post('/api/live-room/guest/respond', {
      'roomId': widget.roomId, 'invitationId': invitationId, 'accept': accept,
    });
  }

  Future<void> _remove(int seat) async {
    await _post('/api/live-room/guest/remove', {
      'roomId': widget.roomId, 'seatNumber': seat,
    });
  }

  @override
  void dispose() {
    _guestUid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('live_rooms').doc(widget.roomId).snapshots(),
      builder: (context, roomSnapshot) {
        final seats = roomSnapshot.data?.data()?['seats'];
        final seatMap = seats is Map ? seats : <String, dynamic>{};
        return Container(
          margin: const EdgeInsets.all(10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF202020), borderRadius: BorderRadius.circular(14)),
          child: SingleChildScrollView(
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('6 Guest Seats', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...List.generate(6, (index) {
                final number = index + 1;
                final value = seatMap['seat$number'];
                final seat = value is Map ? value : <String, dynamic>{};
                final uid = seat['uid']?.toString();
                final name = seat['name']?.toString() ?? '';
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text('$number')),
                  title: Text(uid == null || uid.isEmpty ? 'Seat $number — Empty' : (name.isEmpty ? uid : name), style: const TextStyle(color: Colors.white)),
                  subtitle: uid == null || uid.isEmpty ? null : Text(uid, style: const TextStyle(color: Colors.white54)),
                  trailing: widget.isHost && uid != null && uid.isNotEmpty
                      ? IconButton(onPressed: _busy ? null : () => _run(() => _remove(number)), icon: const Icon(Icons.person_remove, color: Colors.redAccent))
                      : null,
                );
              }),
              if (widget.isHost) ...[
                const Divider(color: Colors.white24),
                TextField(
                  controller: _guestUid,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Guest User ID', labelStyle: TextStyle(color: Colors.white70), hintText: 'Enter the user ID to invite'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: _selectedSeat,
                  dropdownColor: const Color(0xFF303030),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Choose seat', labelStyle: TextStyle(color: Colors.white70)),
                  items: List.generate(6, (i) => DropdownMenuItem(value: i + 1, child: Text('Seat ${i + 1}'))),
                  onChanged: _busy ? null : (v) { if (v != null) setState(() => _selectedSeat = v); },
                ),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: FilledButton(
                  onPressed: _busy ? null : () => _run(_invite),
                  child: Text(_busy ? 'Please wait…' : 'Invite Guest to Seat'),
                )),
              ] else
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _loadInvitations(),
                  builder: (context, invitations) {
                    if (invitations.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (invitations.hasError) {
                      return Text('Could not load invitations: ${invitations.error}',
                          style: const TextStyle(color: Colors.white70));
                    }
                    final pending = invitations.data ?? [];
                    if (pending.isEmpty) {
                      return const Text('No pending guest invitations.',
                          style: TextStyle(color: Colors.white70));
                    }
                    return Column(children: pending.map((data) {
                      final id = data['id']?.toString() ?? '';
                      final seat = data['seatNumber'] ?? '?';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Host invited you to guest seat $seat',
                            style: const TextStyle(color: Colors.white)),
                        trailing: Wrap(spacing: 4, children: [
                          IconButton(
                            onPressed: _busy ? null : () => _run(() => _respond(id, false)),
                            icon: const Icon(Icons.close, color: Colors.redAccent),
                          ),
                          IconButton(
                            onPressed: _busy ? null : () => _run(() => _respond(id, true)),
                            icon: const Icon(Icons.check_circle, color: Colors.greenAccent),
                          ),
                        ]),
                      );
                    }).toList());
                  },
                )
            ],
          ),
          ),
        );
      },
    );
  }
}
), '');
    if (base.isEmpty) throw Exception('Live server is not configured.');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final uri = Uri.parse('$base/api/live-room/guest/invitations')
          .replace(queryParameters: {'roomId': widget.roomId});
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final response = await request.close().timeout(const Duration(seconds: 20));
      final raw = await response.transform(utf8.decoder).join();
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic> || response.statusCode != 200) {
        throw Exception(data is Map ? (data['error'] ?? 'Could not load invitations.') : 'Invalid invitation response.');
      }
      final rows = data['invitations'];
      if (rows is! List) return [];
      return rows.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList();
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _respond(String invitationId, bool accept) async {
    await _post('/api/live-room/guest/respond', {
      'roomId': widget.roomId, 'invitationId': invitationId, 'accept': accept,
    });
    if (accept) widget.onGuestAccepted?.call();
  }

  Future<void> releaseMySeat() async {
    await _post('/api/live-room/guest/leave', {'roomId': widget.roomId});
  }

  Future<void> _remove(int seat) async {
    await _post('/api/live-room/guest/remove', {
      'roomId': widget.roomId, 'seatNumber': seat,
    });
  }

  @override
  void dispose() {
    _guestUid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('live_rooms').doc(widget.roomId).snapshots(),
      builder: (context, roomSnapshot) {
        final seats = roomSnapshot.data?.data()?['seats'];
        final seatMap = seats is Map ? seats : <String, dynamic>{};
        return Container(
          margin: const EdgeInsets.all(10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF202020), borderRadius: BorderRadius.circular(14)),
          child: SingleChildScrollView(
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('6 Guest Seats', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...List.generate(6, (index) {
                final number = index + 1;
                final value = seatMap['seat$number'];
                final seat = value is Map ? value : <String, dynamic>{};
                final uid = seat['uid']?.toString();
                final name = seat['name']?.toString() ?? '';
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text('$number')),
                  title: Text(uid == null || uid.isEmpty ? 'Seat $number — Empty' : (name.isEmpty ? uid : name), style: const TextStyle(color: Colors.white)),
                  subtitle: uid == null || uid.isEmpty ? null : Text(uid, style: const TextStyle(color: Colors.white54)),
                  trailing: widget.isHost && uid != null && uid.isNotEmpty
                      ? IconButton(onPressed: _busy ? null : () => _run(() => _remove(number)), icon: const Icon(Icons.person_remove, color: Colors.redAccent))
                      : null,
                );
              }),
              if (widget.isHost) ...[
                const Divider(color: Colors.white24),
                TextField(
                  controller: _guestUid,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Guest User ID', labelStyle: TextStyle(color: Colors.white70), hintText: 'Enter the user ID to invite'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: _selectedSeat,
                  dropdownColor: const Color(0xFF303030),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Choose seat', labelStyle: TextStyle(color: Colors.white70)),
                  items: List.generate(6, (i) => DropdownMenuItem(value: i + 1, child: Text('Seat ${i + 1}'))),
                  onChanged: _busy ? null : (v) { if (v != null) setState(() => _selectedSeat = v); },
                ),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: FilledButton(
                  onPressed: _busy ? null : () => _run(_invite),
                  child: Text(_busy ? 'Please wait…' : 'Invite Guest to Seat'),
                )),
              ] else
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance.collection('live_room_invitations').where('guestUid', isEqualTo: user.uid).snapshots(),
                  builder: (context, invitations) {
                    final pending = (invitations.data?.docs ?? []).where((d) =>
                      d.data()['roomId'] == widget.roomId && d.data()['status'] == 'pending').toList();
                    if (pending.isEmpty) return const Text('No pending guest invitations.', style: TextStyle(color: Colors.white70));
                    return Column(children: pending.map((doc) {
                      final data = doc.data();
                      final seat = data['seatNumber'] ?? '?';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Host invited you to guest seat $seat', style: const TextStyle(color: Colors.white)),
                        trailing: Wrap(spacing: 4, children: [
                          IconButton(onPressed: _busy ? null : () => _run(() => _respond(doc.id, false)), icon: const Icon(Icons.close, color: Colors.redAccent)),
                          IconButton(onPressed: _busy ? null : () => _run(() => _respond(doc.id, true)), icon: const Icon(Icons.check_circle, color: Colors.greenAccent)),
                        ]),
                      );
                    }).toList());
                  },
                ),
            ],
          ),
          ),
        );
      },
    );
  }
}
