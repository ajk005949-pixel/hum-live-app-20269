
import 'package:flutter/material.dart';

void main() {
  runApp(const HumLiveApp());
}

const pink = Color(0xFFD94391);
const lightPink = Color(0xFFFFF5FA);
const ownerId = 'HUM-OWNER-001';

const roles = [
  'Admin',
  'Streamer',
  'User',
  'Agency Owner',
  'Branch Owner',
];

class HumLiveApp extends StatelessWidget {
  const HumLiveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HUM LIVE',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: pink),
        scaffoldBackgroundColor: lightPink,
        appBarTheme: const AppBarTheme(
          backgroundColor: pink,
          foregroundColor: Colors.white,
          centerTitle: true,
        ),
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
  final idController = TextEditingController();
  String selectedRole = 'User';

  void login() {
    final name = nameController.text.trim();
    final id = idController.text.trim();
    final isOwner = id == ownerId;

    if (!isOwner && name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name')),
      );
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => HomePage(
          userName: isOwner ? 'Super Owner' : name,
          userRole: isOwner ? 'Super Owner' : selectedRole,
        ),
      ),
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    idController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(Icons.live_tv, size: 85, color: pink),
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
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: idController,
                  decoration: const InputDecoration(
                    labelText: 'Owner ID',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 15),
                DropdownButtonFormField<String>(
                  value: selectedRole,
                  decoration: const InputDecoration(
                    labelText: 'Account Type',
                    border: OutlineInputBorder(),
                  ),
                  items: roles.map((role) {
                    return DropdownMenuItem(
                      value: role,
                      child: Text(role),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => selectedRole = value);
                    }
                  },
                ),
                const SizedBox(height: 25),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: login,
                    child: const Text('LOGIN DEMO'),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Demo login only - not secure authentication',
                  style: TextStyle(color: Colors.red),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final String userName;
  final String userRole;

  const HomePage({
    super.key,
    required this.userName,
    required this.userRole,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int index = 0;

  final Map<String, bool> permissions = {
    'Admin': true,
    'Streamer': true,
    'User': true,
    'Agency Owner': true,
    'Branch Owner': true,
  };

  bool get isOwner => widget.userRole == 'Super Owner';

  void message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  void openOwnerPanel() {
    if (!isOwner) {
      message('Only Super Owner can manage permissions');
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OwnerPanel(
          permissions: permissions,
          onChanged: (role, value) {
            setState(() => permissions[role] = value);
          },
        ),
      ),
    );
  }

  Widget homeContent() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Icon(Icons.live_tv, size: 55, color: pink),
                const Text(
                  'Welcome to HUM LIVE',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text('Name: ${widget.userName}'),
                Text('Role: ${widget.userRole}'),
              ],
            ),
          ),
        ),
        if (isOwner)
          ListTile(
            leading: const Icon(Icons.admin_panel_settings, color: pink),
            title: const Text('Super Owner Control'),
            subtitle: const Text('Manage account permissions'),
            onTap: openOwnerPanel,
          ),
        feature(Icons.explore, 'Explore', 'Discover people'),
        feature(Icons.video_call, 'Live', 'Live streaming'),
        feature(Icons.chat, 'Chat', 'Messages'),
        feature(Icons.person, 'Profile', 'Your profile'),
      ],
    );
  }

  Widget feature(IconData icon, String title, String subtitle) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: pink),
        title: Text(title),
        subtitle: Text(subtitle),
        onTap: () {
          if (title == 'Live' && !allowed('Live')) {
            message('Live permission not granted');
          } else if (title == 'Chat' && !allowed('Chat')) {
            message('Chat permission not granted');
          } else {
            message('$title demo is ready');
          }
        },
      ),
    );
  }

  bool allowed(String featureName) {
    if (isOwner) return true;
    if (featureName == 'Live') {
      return widget.userRole == 'Streamer' ||
          widget.userRole == 'Admin' ||
          widget.userRole == 'Agency Owner' ||
          widget.userRole == 'Branch Owner';
    }
    return true;
  }

  Widget pageContent() {
    if (index == 0) return homeContent();

    final names = ['Home', 'Explore', 'Live', 'Chat', 'Profile'];

    if (index == 2 && !allowed('Live')) {
      return const Center(child: Text('Live permission not granted'));
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            [
              Icons.home,
              Icons.explore,
              Icons.video_call,
              Icons.chat,
              Icons.person,
            ][index],
            size: 65,
            color: pink,
          ),
          const SizedBox(height: 12),
          Text(
            names[index],
            style: const TextStyle(fontSize: 25),
          ),
          Text('${names[index]} service will be connected next'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('HUM LIVE'),
        actions: [
          if (isOwner)
            IconButton(
              onPressed: openOwnerPanel,
              icon: const Icon(Icons.admin_panel_settings),
            ),
        ],
      ),
      body: pageContent(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: index,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: pink,
        onTap: (value) => setState(() => index = value),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.explore),
            label: 'Explore',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.video_call),
            label: 'Live',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat),
            label: 'Chat',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class OwnerPanel extends StatefulWidget {
  final Map<String, bool> permissions;
  final Function(String, bool) onChanged;

  const OwnerPanel({
    super.key,
    required this.permissions,
    required this.onChanged,
  });

  @override
  State<OwnerPanel> createState() => _OwnerPanelState();
}

class _OwnerPanelState extends State<OwnerPanel> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Super Owner Control')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            child: ListTile(
              leading: Icon(Icons.verified_user, color: pink),
              title: Text('Super Owner'),
              subtitle: Text('HUM-OWNER-001'),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Manage Role Access',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...roles.map((role) {
            return Card(
              child: SwitchListTile(
                title: Text(role),
                subtitle: const Text('Account access'),
                value: widget.permissions[role] ?? false,
                activeColor: pink,
                onChanged: (value) {
                  widget.onChanged(role, value);
                  setState(() {});
                },
              ),
            );
          }),
          const SizedBox(height: 12),
          const Text(
            'Only the Super Owner can change these demo permissions.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
