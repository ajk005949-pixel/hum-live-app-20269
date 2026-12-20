import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../main.dart';

class StreamerDashboardPage extends StatelessWidget {
  const StreamerDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Streamer Dashboard',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF241426),
        foregroundColor: Colors.white,
      ),
      body: user == null
          ? const Center(child: Text('Please sign in to view your dashboard.'))
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('live_rooms')
                  .where('hostUid', isEqualTo: user.uid)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Your live activity could not be loaded. Please try again later.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: humPink),
                  );
                }

                final rooms = snapshot.data?.docs ?? [];
                final liveRooms = rooms
                    .where((room) => room.data()['status'] == 'live')
                    .toList()
                  ..sort(_newestFirst);
                final history = rooms
                    .where((room) => room.data()['status'] != 'live')
                    .toList()
                  ..sort(_newestFirst);
                final recordedDuration = history.fold<Duration>(
                  Duration.zero,
                  (total, room) => total + _recordedDuration(room.data()),
                );

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [const Color(0xFF241426), humPink, const Color(0xFFE98DBB)],
                        ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.video_camera_front,
                              color: Colors.white, size: 38),
                          SizedBox(height: 10),
                          Text('Your Streaming Activity',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold)),
                          SizedBox(height: 5),
                          Text(
                            'Live room activity from your HUM LIVE account',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: _summaryCard('Total Sessions',
                              rooms.length.toString(), Icons.history),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _summaryCard('Live Now',
                              liveRooms.length.toString(), Icons.live_tv),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _summaryCard('Ended',
                              history.length.toString(), Icons.check_circle),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _summaryCard('Recorded Live Time',
                        _durationLabel(recordedDuration), Icons.schedule),
                    const SizedBox(height: 22),
                    const Text('Currently Live',
                        style: TextStyle(
                            fontSize: 19, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    if (liveRooms.isEmpty)
                      _emptyCard('You do not have an active live room.')
                    else
                      ...liveRooms.map((room) => _roomCard(room, true)),
                    const SizedBox(height: 22),
                    const Text('Live History',
                        style: TextStyle(
                            fontSize: 19, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    if (history.isEmpty)
                      _emptyCard(
                          'Your completed live sessions will appear here.')
                    else
                      ...history.map((room) => _roomCard(room, false)),
                    const SizedBox(height: 18),
                    const Text(
                      'Gift totals, wallet earnings, and revenue shares are not displayed until verified backend transaction records are available. No demo amounts are shown.',
                      style: TextStyle(color: Colors.black54, fontSize: 12),
                    ),
                  ],
                );
              },
            ),
    );
  }

  static int _newestFirst(
    QueryDocumentSnapshot<Map<String, dynamic>> a,
    QueryDocumentSnapshot<Map<String, dynamic>> b,
  ) =>
      _roomDate(b.data()).compareTo(_roomDate(a.data()));

  static DateTime _roomDate(Map<String, dynamic> data) {
    final value = data['createdAt'];
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  static DateTime? _endedDate(Map<String, dynamic> data) {
    final value = data['endedAt'];
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  static Duration _recordedDuration(Map<String, dynamic> data) {
    final start = _roomDate(data);
    final end = _endedDate(data);
    if (start.millisecondsSinceEpoch == 0 || end == null || end.isBefore(start)) {
      return Duration.zero;
    }
    return end.difference(start);
  }

  static String _durationLabel(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours == 0) return '${minutes}m';
    return '${hours}h ${minutes}m';
  }

  static String _dateTimeLabel(DateTime date) {
    if (date.millisecondsSinceEpoch == 0) return 'Date unavailable';
    final local = date.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  static Widget _summaryCard(String title, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: humPink.withOpacity(0.12)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.045), blurRadius: 9, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: humLightPink, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: humPink, size: 21),
          ),
          const SizedBox(height: 9),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.black87)),
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.black54)),
        ],
      ),
    );
  }

  static Widget _emptyCard(String message) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(message,
              style: const TextStyle(color: Colors.black54)),
        ),
      );

  static Widget _roomCard(
    QueryDocumentSnapshot<Map<String, dynamic>> room,
    bool isLive,
  ) {
    final data = room.data();
    final title = (data['title'] ?? 'Untitled Live').toString();
    final startedAt = _roomDate(data);
    final endedAt = _endedDate(data);
    final details = isLive
        ? 'Started: ${_dateTimeLabel(startedAt)}'
        : endedAt == null
            ? 'Started: ${_dateTimeLabel(startedAt)} • End time unavailable'
            : 'Duration: ${_durationLabel(_recordedDuration(data))} • Ended: ${_dateTimeLabel(endedAt)}';

    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isLive ? Colors.red.shade50 : humLightPink,
          child: Icon(isLive ? Icons.sensors : Icons.history,
              color: isLive ? Colors.red : humPink),
        ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(details),
        isThreeLine: !isLive,
        trailing: Text(isLive ? 'LIVE' : 'ENDED',
            style: TextStyle(
                color: isLive ? Colors.red : Colors.black54,
                fontWeight: FontWeight.bold,
                fontSize: 11)),
      ),
    );
  }
}
