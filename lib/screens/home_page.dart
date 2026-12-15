
import 'package:flutter/material.dart';

// HUM LIVE Theme Colors
const Color humPink = Color(0xFFD94391);
const Color humLightPink = Color(0xFFFFF5FA);
const Color humGold = Color(0xFFD4AF37);
const Color humBlack = Color(0xFF222222);

class HomePage extends StatefulWidget {
  final String name;
  final String role;
  final String country;
  final String callingCode;

  const HomePage({
    super.key,
    required this.name,
    required this.role,
    required this.country,
    required this.callingCode,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedIndex = 0;
  int coins = 1000;

  bool isLive = false;
  bool liveEnabled = true;
  bool chatEnabled = true;
  bool giftsEnabled = true;

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void changePage(int index) {
    setState(() {
      selectedIndex = index;
    });
  }

  void toggleLive() {
    if (!liveEnabled) {
      showMessage('Live System is disabled');
      return;
    }

    setState(() {
      isLive = !isLive;
    });

    showMessage(
      isLive ? 'Demo Live Started' : 'Demo Live Ended',
    );
  }

  void sendGift() {
    if (!giftsEnabled) {
      showMessage('Gifts System is disabled');
      return;
    }

    if (coins < 100) {
      showMessage('Not enough coins');
      return;
    }

    setState(() {
      coins -= 100;
    });

    showMessage('Demo gift sent!');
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
        activeColor: humPink,
        onChanged: onChanged,
      ),
    );
  }

  Widget dashboard() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Welcome, ${widget.name}',
          style: const TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: humPink,
          ),
        ),
        Text('Account: ${widget.role}'),
        const SizedBox(height: 20),

        if (widget.role == 'Super Owner') ...[
          const Text(
            'SUPER OWNER CONTROL PANEL',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: humPink,
            ),
          ),
          const SizedBox(height: 10),
          controlTile('Live System', liveEnabled, (value) {
            setState(() {
              liveEnabled = value;
              if (!value) isLive = false;
            });
          }),
          controlTile('Chat System', chatEnabled, (value) {
            setState(() => chatEnabled = value);
          }),
          controlTile('Gifts System', giftsEnabled, (value) {
            setState(() => giftsEnabled = value);
          }),
        ],

        if (widget.role == 'Agency Owner') ...[
          const Text(
            'AGENCY DASHBOARD',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: humPink,
            ),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.groups, color: humPink),
              title: Text('Agency Members'),
              subtitle: Text('Demo agency members'),
            ),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.bar_chart, color: humPink),
              title: Text('Agency Reports'),
              subtitle: Text('Demo agency reports'),
            ),
          ),
        ],

        Card(
          child: ListTile(
            leading: const Icon(
              Icons.account_balance_wallet,
              color: humPink,
            ),
            title: const Text('My Wallet'),
            subtitle: Text('$coins Demo Coins'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => changePage(4),
          ),
        ),

        Card(
          child: ListTile(
            leading: const Icon(Icons.live_tv, color: humPink),
            title: const Text('Live Streaming'),
            subtitle: Text(
              isLive ? 'You are live (Demo)' : 'Start a demo live',
            ),
            trailing: ElevatedButton(
              onPressed: toggleLive,
              child: Text(isLive ? 'End' : 'Start'),
            ),
          ),
        ),

        Card(
          child: ListTile(
            leading: const Icon(Icons.card_giftcard, color: humPink),
            title: const Text('Send Gift'),
            subtitle: const Text('Demo gift costs 100 coins'),
            trailing: ElevatedButton(
              onPressed: sendGift,
              child: const Text('Send'),
            ),
          ),
        ),
      ],
    );
  }

  Widget explorePage() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        Text(
          'Explore HUM LIVE',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: humPink,
          ),
        ),
        SizedBox(height: 15),
        Card(
          child: ListTile(
            leading: Icon(Icons.video_library, color: humPink),
            title: Text('Popular Live Rooms'),
            subtitle: Text('Live rooms will appear here'),
          ),
        ),
        Card(
          child: ListTile(
            leading: Icon(Icons.people, color: humPink),
            title: Text('Discover Users'),
            subtitle: Text('Find people on HUM LIVE'),
          ),
        ),
        Card(
          child: ListTile(
            leading: Icon(Icons.star, color: humGold),
            title: Text('Premium Rooms'),
            subtitle: Text('Premium room feature planned'),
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
          const Icon(Icons.live_tv, size: 80, color: humPink),
          const SizedBox(height: 15),
          const Text(
            'HUM LIVE',
            style: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Text('Live Streaming Demo'),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: toggleLive,
            child: Text(isLive ? 'End Live' : 'Start Live'),
          ),
          const SizedBox(height: 10),
          Text(
            isLive ? 'You are LIVE (Demo)' : 'You are offline',
          ),
          const SizedBox(height: 15),
          const Text('Multi Guest: Up to 6 guests planned'),
        ],
      ),
    );
  }

  Widget chatPage() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.chat, size: 75, color: humPink),
          const SizedBox(height: 15),
          const Text(
            'HUM LIVE CHAT',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            chatEnabled
                ? 'Chat demo - server not connected'
                : 'Chat System is disabled',
          ),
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
            color: humPink,
          ),
          const SizedBox(height: 10),
          const Text(
            'MY WALLET',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            '$coins Demo Coins',
            style: const TextStyle(
              fontSize: 25,
              color: humPink,
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () {
              setState(() => coins += 500);
              showMessage('500 Demo Coins added');
            },
            child: const Text('Add 500 Demo Coins'),
          ),
          const SizedBox(height: 15),
          const Text('Recharge and withdrawals: Backend pending'),
        ],
      ),
    );
  }

  Widget profilePage() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 15),
        const Center(
          child: CircleAvatar(
            radius: 48,
            backgroundColor: humPink,
            child: Icon(
              Icons.person,
              size: 55,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 15),
        Center(
          child: Text(
            widget.name,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Center(child: Text(widget.role)),
        const SizedBox(height: 20),

        Card(
          child: ListTile(
            leading: const Icon(Icons.badge, color: humPink),
            title: const Text('User ID'),
            subtitle: const Text('Demo ID'),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.flag, color: humPink),
            title: const Text('Country'),
            subtitle: Text(
              '${widget.country} (${widget.callingCode})',
            ),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.people, color: humPink),
            title: Text('Followers and Following'),
            subtitle: Text('Profile statistics planned'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.video_camera_front, color: humPink),
            title: Text('Streamer Status'),
            subtitle: Text('Streaming is a User capability'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.card_giftcard, color: humGold),
            title: Text('Received Gifts'),
            subtitle: Text('Gift history planned'),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.settings, color: humPink),
            title: const Text('Profile Settings'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => changePage(6),
          ),
        ),
      ],
    );
  }

  Widget settingsPage() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Settings',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: humPink,
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person, color: humPink),
            title: const Text('Account Settings'),
            subtitle: Text(widget.name),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.flag, color: humPink),
            title: const Text('Country Selection'),
            subtitle: Text(
              '${widget.country} ${widget.callingCode}',
            ),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.language, color: humPink),
            title: Text('Language'),
            subtitle: Text('Urdu / English'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.lock, color: humPink),
            title: Text('Privacy and Security'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.notifications, color: humPink),
            title: Text('Notifications'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.block, color: humPink),
            title: Text('Block List'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.help, color: humPink),
            title: Text('Help and Support'),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Logout'),
            onTap: () {
              Navigator.of(context).pop();
            },
          ),
        ),
      ],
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
      settingsPage(),
    ];

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text(
          'HUM LIVE',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: humPink,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () => changePage(4),
            icon: const Icon(
              Icons.account_balance_wallet,
              color: humPink,
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: humPink.withValues(alpha: 0.15),
        selectedIndex: selectedIndex > 5 ? 5 : selectedIndex,
        onDestinationSelected: (index) {
          changePage(index);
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
