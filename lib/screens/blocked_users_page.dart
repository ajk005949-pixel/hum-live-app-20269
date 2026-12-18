import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../main.dart';

class BlockedUsersPage extends StatefulWidget {
  const BlockedUsersPage({super.key});

  @override
  State<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends State<BlockedUsersPage> {
  final TextEditingController _userIdController = TextEditingController();
  bool _saving = false;

  CollectionReference<Map<String, dynamic>>? get _blockedCollection {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('blocked_users');
  }

  @override
  void dispose() {
    _userIdController.dispose();
    super.dispose();
  }

  Future<void> _addBlockedUser() async {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    final blockedUid = _userIdController.text.trim();
    if (currentUid == null) {
      _message('Please sign in again.');
      return;
    }
    if (blockedUid.isEmpty ||
        blockedUid.length > 128 ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(blockedUid)) {
      _message('Enter a valid HUM LIVE user ID.');
      return;
    }
    if (blockedUid == currentUid) {
      _message('You cannot block your own account.');
      return;
    }

    setState(() => _saving = true);
    try {
      await _blockedCollection!.doc(blockedUid).set({
        'blockedUserId': blockedUid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _userIdController.clear();
      if (mounted) _message('User added to your blocked list.');
    } on FirebaseException catch (error) {
      if (mounted) {
        _message(error.code == 'permission-denied'
            ? 'Blocked-user security rules are not deployed yet.'
            : 'Could not block this user. Please try again.');
      }
    } catch (_) {
      if (mounted) _message('Could not block this user. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _unblock(String uid) async {
    try {
      await _blockedCollection!.doc(uid).delete();
      if (mounted) _message('User removed from your blocked list.');
    } catch (_) {
      if (mounted) _message('Could not unblock this user. Please try again.');
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final collection = _blockedCollection;
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Blocked Users',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: humPink,
        foregroundColor: Colors.white,
      ),
      body: collection == null
          ? const Center(child: Text('Please sign in to manage blocked users.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Block a user',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        const Text(
                          'Enter the exact HUM LIVE user ID. You can remove a user from this list at any time.',
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _userIdController,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: 'HUM LIVE user ID',
                            prefixIcon: Icon(Icons.person_search),
                          ),
                          onSubmitted: (_) => _saving ? null : _addBlockedUser(),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _addBlockedUser,
                            icon: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white),
                                  )
                                : const Icon(Icons.block),
                            label: Text(_saving ? 'Saving…' : 'Block user'),
                            style: FilledButton.styleFrom(
                                backgroundColor: humPink),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text('Your blocked list',
                    style: TextStyle(
                        fontSize: 19, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: collection.orderBy('createdAt', descending: true).snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'Could not load blocked users. Check your connection and confirm the latest Firestore security rules are deployed.',
                          ),
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final docs = snapshot.data!.docs;
                    if (docs.isEmpty) {
                      return const Card(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Icon(Icons.block, size: 34, color: Colors.black45),
                              SizedBox(height: 8),
                              Text('You have not blocked anyone yet.'),
                            ],
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: docs.map((doc) {
                        final blockedUid =
                            (doc.data()['blockedUserId'] ?? doc.id).toString();
                        return Card(
                          color: Colors.white,
                          child: ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.person),
                            ),
                            title: const Text('Blocked HUM LIVE user'),
                            subtitle: SelectableText(blockedUid),
                            trailing: TextButton(
                              onPressed: () => _unblock(blockedUid),
                              child: const Text('Unblock'),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'Note: This securely stores your personal block list. Automatic filtering of chat messages, live-room invitations, and profile interactions still needs to be connected to the same list.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
    );
  }
}
