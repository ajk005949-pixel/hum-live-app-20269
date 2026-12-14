

import 'package:flutter/material.dart';
import '../main.dart';

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  final TextEditingController titleController =
      TextEditingController();

  bool isLive = false;
  bool isMicOn = true;
  bool isCameraOn = true;
  int viewers = 0;
  int likes = 0;

  final List<Map<String, String>> liveRooms = [
    {'name': 'Music Live', 'host': 'Ali', 'viewers': '125'},
    {'name': 'Friends Chat', 'host': 'Sara', 'viewers': '89'},
    {'name': 'Gaming Room', 'host': 'Ahmed', 'viewers': '210'},
    {'name': 'Entertainment', 'host': 'Ayesha', 'viewers': '65'},
  ];

  void startLive() {
    if (titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter live title')),
      );
      return;
    }

    setState(() {
      isLive = true;
      viewers = 1;
    });
  }

  void stopLive() {
    setState(() {
      isLive = false;
      viewers = 0;
    });
  }

  @override
  void dispose() {
    titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('HUM LIVE'),
        actions: [
          IconButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Live notifications coming soon'),
                ),
              );
            },
            icon: const Icon(Icons.notifications),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [humPink, humGold],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.live_tv,
                  color: Colors.white,
                  size: 45,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Go Live on HUM LIVE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(
                    hintText: 'Enter your live title',
                    filled: true,
                    fillColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 15),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: humPink,
                    ),
                    onPressed: isLive ? stopLive : startLive,
                    child: Text(
                      isLive ? 'End Demo Live' : 'Start Demo Live',
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          if (isLive)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Row(
                    children: [
                      Icon(Icons.circle, color: Colors.red, size: 12),
                      SizedBox(width: 6),
                      Text(
                        'LIVE NOW',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 25),
                  const Icon(
                    Icons.videocam,
                    color: Colors.white,
                    size: 55,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    titleController.text,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.visibility, color: Colors.white),
                      const SizedBox(width: 5),
                      Text(
                        '$viewers viewers',
                        style: const TextStyle(color: Colors.white),
                      ),
                      const SizedBox(width: 20),
                      const Icon(Icons.favorite, color: Colors.pink),
                      const SizedBox(width: 5),
                      Text(
                        '$likes likes',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        onPressed: () {
                          setState(() => isMicOn = !isMicOn);
                        },
                        icon: Icon(
                          isMicOn ? Icons.mic : Icons.mic_off,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          setState(() => isCameraOn = !isCameraOn);
                        },
                        icon: Icon(
                          isCameraOn
                              ? Icons.videocam
                              : Icons.videocam_off,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          setState(() => likes++);
                        },
                        icon: const Icon(
                          Icons.favorite,
                          color: Colors.pink,
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'Demo preview only - camera and microphone are not connected.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 20),

          const Text(
            'Multi Guest Live',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),

          Card(
            child: ListTile(
              leading: const Icon(
                Icons.groups,
                color: humPink,
                size: 32,
              ),
              title: const Text('Up to 6 Guests'),
              subtitle: const Text(
                'Invite guests to join your live room',
              ),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Multi Guest service coming soon'),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Premium Gift Entry',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.workspace_premium, color: humGold),
              title: Text('Host Premium Room'),
              subtitle: Text(
                'Entry requires a gift selected by the host',
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Popular Live Rooms',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          ...liveRooms.map(
            (room) => Card(
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: humPink,
                  child: Icon(Icons.person, color: Colors.white),
                ),
                title: Text(room['name']!),
                subtitle: Text('Host: ${room['host']}'),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.visibility, size: 18),
                    Text(room['viewers']!),
                  ],
                ),
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${room['name']} is a demo room',
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
