
import 'package:flutter/material.dart';
import '../main.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController messageController =
      TextEditingController();

  final List<Map<String, dynamic>> chats = [
    {
      'name': 'Ali',
      'message': 'Hello! How are you?',
      'time': '10:30 AM',
      'unread': 2,
      'online': true,
    },
    {
      'name': 'Sara',
      'message': 'Thanks for the gift!',
      'time': '09:45 AM',
      'unread': 1,
      'online': true,
    },
    {
      'name': 'Ahmed',
      'message': 'See you in live room',
      'time': 'Yesterday',
      'unread': 0,
      'online': false,
    },
    {
      'name': 'Ayesha',
      'message': 'Nice to meet you',
      'time': 'Yesterday',
      'unread': 0,
      'online': true,
    },
  ];

  final List<Map<String, String>> messages = [
    {
      'text': 'Welcome to HUM LIVE Chat!',
      'sender': 'other',
    },
    {
      'text': 'Hello! How are you?',
      'sender': 'me',
    },
  ];

  String selectedUser = '';

  void openChat(String name) {
    setState(() {
      selectedUser = name;
      messages.clear();
      messages.add({
        'text': 'Welcome to your chat with $name!',
        'sender': 'other',
      });
    });
  }

  void sendMessage() {
    final text = messageController.text.trim();

    if (text.isEmpty) return;

    setState(() {
      messages.add({
        'text': text,
        'sender': 'me',
      });
      messageController.clear();
    });
  }

  @override
  void dispose() {
    messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          selectedUser.isEmpty ? 'HUM LIVE Chat' : selectedUser,
        ),
        leading: selectedUser.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  setState(() => selectedUser = '');
                },
              )
            : null,
        actions: [
          IconButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Chat options coming soon'),
                ),
              );
            },
            icon: const Icon(Icons.more_vert),
          ),
        ],
      ),
      body: selectedUser.isEmpty
          ? chatList()
          : conversationPage(),
    );
  }

  Widget chatList() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search friends...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),

        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Recent Chats',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),

        Expanded(
          child: ListView.builder(
            itemCount: chats.length,
            itemBuilder: (context, index) {
              final chat = chats[index];

              return Card(
                margin: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                color: Colors.white,
                child: ListTile(
                  leading: Stack(
                    children: [
                      const CircleAvatar(
                        radius: 26,
                        backgroundColor: humPink,
                        child: Icon(
                          Icons.person,
                          color: Colors.white,
                        ),
                      ),
                      if (chat['online'] == true)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  title: Text(
                    chat['name'],
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    chat['message'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        chat['time'],
                        style: const TextStyle(fontSize: 11),
                      ),
                      if (chat['unread'] > 0)
                        CircleAvatar(
                          radius: 10,
                          backgroundColor: humPink,
                          child: Text(
                            '${chat['unread']}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                            ),
                          ),
                        ),
                    ],
                  ),
                  onTap: () => openChat(chat['name']),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget conversationPage() {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: messages.length,
            itemBuilder: (context, index) {
              final message = messages[index];
              final isMe = message['sender'] == 'me';

              return Align(
                alignment: isMe
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  padding: const EdgeInsets.all(12),
                  constraints: const BoxConstraints(maxWidth: 270),
                  decoration: BoxDecoration(
                    color: isMe ? humPink : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    message['text']!,
                    style: TextStyle(
                      color: isMe ? Colors.white : Colors.black,
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                IconButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Voice messages coming soon'),
                      ),
                    );
                  },
                  icon: const Icon(
                    Icons.mic,
                    color: humPink,
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: messageController,
                    decoration: InputDecoration(
                      hintText: 'Type a message...',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    onSubmitted: (_) => sendMessage(),
                  ),
                ),
                IconButton(
                  onPressed: sendMessage,
                  icon: const Icon(
                    Icons.send,
                    color: humPink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

