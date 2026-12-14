

import 'package:flutter/material.dart';
import '../main.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  String selectedFilter = 'All';

  final List<Map<String, dynamic>> notifications = [
    {
      'title': 'New Follower',
      'message': 'Ali Khan started following you.',
      'time': '2 minutes ago',
      'type': 'Followers',
      'icon': Icons.person_add,
      'read': false,
    },
    {
      'title': 'Gift Received',
      'message': 'You received a Rose gift.',
      'time': '15 minutes ago',
      'type': 'Gifts',
      'icon': Icons.card_giftcard,
      'read': false,
    },
    {
      'title': 'Live Room',
      'message': 'Sara Noor is live now. Join the room!',
      'time': '30 minutes ago',
      'type': 'Live',
      'icon': Icons.live_tv,
      'read': true,
    },
    {
      'title': 'New Message',
      'message': 'Ahmed Raza sent you a message.',
      'time': '1 hour ago',
      'type': 'Messages',
      'icon': Icons.chat,
      'read': true,
    },
    {
      'title': 'HUM LIVE Announcement',
      'message': 'Welcome to the HUM LIVE community!',
      'time': 'Yesterday',
      'type': 'System',
      'icon': Icons.campaign,
      'read': true,
    },
    {
      'title': 'Weekly Event',
      'message': 'A new weekly ranking event is available.',
      'time': 'Yesterday',
      'type': 'Events',
      'icon': Icons.emoji_events,
      'read': true,
    },
  ];

  List<Map<String, dynamic>> get filteredNotifications {
    if (selectedFilter == 'All') {
      return notifications;
    }

    return notifications.where((item) {
      return item['type'] == selectedFilter;
    }).toList();
  }

  void markAllAsRead() {
    setState(() {
      for (final item in notifications) {
        item['read'] = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Notifications',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: humPink,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Mark all as read',
            icon: const Icon(Icons.done_all),
            onPressed: markAllAsRead,
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 12),

          SizedBox(
            height: 45,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                'All',
                'Followers',
                'Gifts',
                'Live',
                'Messages',
                'System',
                'Events',
              ].map((filter) {
                final selected = selectedFilter == filter;

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter),
                    selected: selected,
                    selectedColor: humPink,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.black,
                    ),
                    onSelected: (_) {
                      setState(() {
                        selectedFilter = filter;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 10),

          Expanded(
            child: filteredNotifications.isEmpty
                ? const Center(
                    child: Text('No notifications found'),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: filteredNotifications.length,
                    itemBuilder: (context, index) {
                      final item = filteredNotifications[index];
                      final isRead = item['read'] as bool;

                      return Card(
                        color: isRead
                            ? Colors.white
                            : const Color(0xFFFFE4F0),
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(10),
                          leading: CircleAvatar(
                            backgroundColor: humPink,
                            child: Icon(
                              item['icon'] as IconData,
                              color: Colors.white,
                            ),
                          ),
                          title: Text(
                            item['title'] as String,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 5),
                              Text(item['message'] as String),
                              const SizedBox(height: 5),
                              Text(
                                item['time'] as String,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                          trailing: isRead
                              ? const Icon(
                                  Icons.check_circle,
                                  color: Colors.grey,
                                  size: 18,
                                )
                              : const Icon(
                                  Icons.circle,
                                  color: humPink,
                                  size: 12,
                                ),
                          onTap: () {
                            setState(() {
                              item['read'] = true;
                            });
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
