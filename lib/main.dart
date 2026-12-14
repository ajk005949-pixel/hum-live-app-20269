
import 'package:flutter/material.dart';

void main() {
  runApp(const HumLiveApp());
}

const Color pink = Color(0xFFD94391);
const String ownerCode = 'HUM-OWNER-001';

class HumLiveApp extends StatelessWidget {
  const HumLiveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HUM LIVE',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: pink),
        useMaterial3: true,
      ),
      home: const LoginPage(),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final nameController = TextEditingController();
  final codeController = TextEditingController();
  String role = 'User';

  void login() {
    final name = nameController.text.trim();
    final code = codeController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your name')),
      );
      return;
    }

    final isOwner = code == ownerCode;

    if (code.isNotEmpty && !isOwner) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid owner code')),
      );
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => HomePage(
          name: name,
          role: isOwner ? 'Super Owner' : role,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF5FA),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(Icons.live_tv, color: pink, size: 75),
              const SizedBox(height: 12),
              const Text(
                'HUM LIVE',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: pink,
                ),
              ),
              const Text('Welcome to HUM LIVE'),
              const SizedBox(height: 30),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Your Name',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person),
                ),
              ),
              const SizedBox(height: 15),
              DropdownButtonFormField<String>(
                value: role,
                decoration: const InputDecoration(
                  labelText: 'Account Type',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'User',
                    child: Text('User'),
                  ),
                  DropdownMenuItem(
                    value: 'Agency Owner',
                    child: Text('Agency Owner'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => role = value);
                },
              ),
              const SizedBox(height: 15),
              TextField(
                controller: codeController,
                decoration: const InputDecoration(
                  labelText: 'Super Owner Code (Owner only)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock),
                ),
              ),
              const SizedBox(height: 25),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: pink,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: login,
                  child: const Text(
                    'LOGIN',
                    style: TextStyle(fontSize: 17),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              const Text(
                'Demo Owner Code: HUM-OWNER-001',
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final String name;
  final String role;

  const HomePage({
    super.key,
    required this.name,
    required this.role,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedIndex = 0;
  int coins = 1000;
  bool liveEnabled = true;
  bool chatEnabled = true;
  bool giftsEnabled = true;
  bool isLive = false;

  void message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  Widget dashboard() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Welcome, ${widget.name}',
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text('Account: ${widget.role}'),
        const SizedBox(height: 20),
        if (widget.role == 'Super Owner') ...[
          const Text(
            'SUPER OWNER CONTROL PANEL',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: pink,
            ),
          ),
          const SizedBox(height: 10),
          controlTile('Live System', liveEnabled, (v) {
            setState(() => liveEnabled = v);
          }),
          controlTile('Chat System', chatEnabled, (v) {
            setState(() => chatEnabled = v);
          }),
          controlTile('Gifts System', giftsEnabled, (v) {
            setState(() => giftsEnabled = v);
          }),
          const SizedBox(height: 20),
        ],
        if (widget.role == 'Agency Owner') ...[
          const Text(
            'AGENCY DASHBOARD',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: pink,
            ),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.groups, color: pink),
              title: Text('Agency Members'),
              subtitle: Text('Demo agency dashboard'),
            ),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.bar_chart, color: pink),
              title: Text('Agency Reports'),
              subtitle: Text('Demo reports'),
            ),
          ),
        ],
        Card(
          child: ListTile(
            leading: const Icon(Icons.account_balance_wallet, color: pink),
            title: const Text('My Wallet'),
            subtitle: Text('$coins Demo Coins'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => setState(() => selectedIndex = 4),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.live_tv, color: pink),
            title: const Text('Live Streaming'),
            subtitle: Text(isLive ? 'You are live (demo)' : 'Start a demo live'),
            trailing: ElevatedButton(
              onPressed: liveEnabled
                  ? () {
                      setState(() => isLive = !isLive);
                      message(isLive ? 'Demo Live Started' : 'Demo Live Ended');
                    }
                  : null,
              child: Text(isLive ? 'End' : 'Start'),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.card_giftcard, color: pink),
            title: const Text('Send Gift'),
            subtitle: const Text('Send a demo gift for 100 coins'),
            trailing: ElevatedButton(
              onPressed: giftsEnabled
                  ? () {
                      if (coins >= 100) {
                        setState(() => coins -= 100);
                        message('Demo gift sent!');
                      } else {
                        message('Not enough coins');
                      }
                    }
                  : null,
              child: const Text('Send'),
            ),
          ),
        ),
      ],
    );
  }

  Widget controlTile(
    String title,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Card(
      child: SwitchListTile(
        title: Text(title),
        value: value,
        activeColor: pink,
        onChanged: onChanged,
      ),
    );
  }

  Widget explorePage() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        Text(
          'Explore',
          style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 15),
        Card(
          child: ListTile(
            leading: Icon(Icons.video_library, color: pink),
            title: Text('Popular Live Rooms'),
            subtitle: Text('Live rooms will appear here'),
          ),
        ),
        Card(
          child: ListTile(
            leading: Icon(Icons.people, color: pink),
            title: Text('Discover Users'),
            subtitle: Text('Find people on HUM LIVE'),
          ),
        ),
      ],
    );
  }

  Widget livePage() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.live_tv, size: 80, color: pink),
          const SizedBox(height: 15),
          const Text(
            'HUM LIVE',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const Text('Live streaming demo'),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: liveEnabled
                ? () {
                    setState(() => isLive = !isLive);
                    message(isLive ? 'Demo Live Started' : 'Demo Live Ended');
                  }
                : null,
            child: Text(isLive ? 'End Live' : 'Start Live'),
          ),
          Text(isLive ? 'You are LIVE (Demo)' : 'You are offline'),
        ],
      ),
    );
  }

  Widget chatPage() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.chat, size: 75, color: pink),
          const SizedBox(height: 15),
          const Text(
            'HUM LIVE CHAT',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const Text('Chat feature demo - server not connected'),
        ],
      ),
    );
  }

  Widget walletPage() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.account_balance_wallet,
            size: 75,
            color: pink,
          ),
          const Text(
            'MY WALLET',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          Text(
            '$coins Coins',
            style: const TextStyle(fontSize: 25, color: pink),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () {
              setState(() => coins += 500);
              message('500 demo coins added');
            },
            child: const Text('Add 500 Demo Coins'),
          ),
        ],
      ),
    );
  }

  Widget profilePage() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircleAvatar(
            radius: 45,
            backgroundColor: pink,
            child: Icon(Icons.person, size: 50, color: Colors.white),
          ),
          const SizedBox(height: 15),
          Text(
            widget.name,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(widget.role),
          const SizedBox(height: 15),
          const Text('HUM LIVE Profile'),
          const Text('Streamer is a User capability.'),
          const Text('Stream moderators only manage their own stream.'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      dashboard(),
      explorePage(),
      livePage(),
      chatPage(),
      walletPage(),
      profilePage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'HUM LIVE',
          style: TextStyle(
            color: pink,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: () => setState(() => selectedIndex = 4),
            icon: const Icon(Icons.account_balance_wallet, color: pink),
          ),
        ],
      ),
      body: pages[selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() => selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore),
            label: 'Explore',
          ),
          NavigationDestination(
            icon: Icon(Icons.live_tv),
            label: 'Live',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.wallet),
            label: 'Wallet',
          ),
          NavigationDestination(
            icon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
