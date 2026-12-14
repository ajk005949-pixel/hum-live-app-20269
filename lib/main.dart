
import 'package:flutter/material.dart';

void main() {
  runApp(const HumLiveApp());
}

const pink = Color(0xFFD94391);
const rose = Color(0xFFF5A6CC);
const background = Color(0xFFFFF5FA);
const black = Color(0xFF171717);

class HumLiveApp extends StatelessWidget {
  const HumLiveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HUM LIVE',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: background,
        colorScheme: ColorScheme.fromSeed(seedColor: pink),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;

  void showMessage(String name) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$name جلد دستیاب ہوگا')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: background,
        title: const Text(
          '♥ HUM LIVE',
          style: TextStyle(
            color: black,
            fontWeight: FontWeight.w900,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () => showMessage('Notifications'),
            icon: const Icon(Icons.notifications_none),
          ),
          IconButton(
            onPressed: () => showMessage('Wallet'),
            icon: const Icon(Icons.account_balance_wallet_outlined),
          ),
        ],
      ),
      body: IndexedStack(
        index: tab,
        children: [
          homePage(),
          simplePage('Explore', Icons.explore),
          simplePage('Go Live', Icons.videocam),
          simplePage('Messages', Icons.chat),
          simplePage('Profile', Icons.person),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) {
          setState(() => tab = value);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            label: 'Explore',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle, color: pink, size: 30),
            label: 'Live',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_outlined),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget homePage() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFFDCEC), rose],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'خوش آمدید!',
                style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                  color: black,
                ),
              ),
              SizedBox(height: 8),
              Text(
                'HUM LIVE پر دوستوں سے ملیں، لائیو آئیں اور خوشیاں بانٹیں۔',
                style: TextStyle(color: black, fontSize: 15),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Live Rooms',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 125,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              room('Host 01'),
              room('Host 02'),
              room('Host 03'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'HUM LIVE Features',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.4,
          children: [
            feature(Icons.video_call, 'Live Streaming', 'لائیو ویڈیو'),
            feature(Icons.groups, '6-Person Room', 'چھ افراد کا روم'),
            feature(Icons.card_giftcard, 'Gifts & Coins', 'گفٹس اور کوائنز'),
            feature(Icons.workspace_premium, 'VIP Premium', 'پریمیم ممبرشپ'),
            feature(Icons.account_balance_wallet, 'Wallet', 'والٹ اور ٹاپ اپ'),
            feature(Icons.admin_panel_settings, 'Admin Panel', 'ایڈمن کنٹرول'),
          ],
        ),
        const SizedBox(height: 18),
        const Text(
          'ادائیگی اور لائیو ویڈیو کے فیچرز کو اگلے مرحلے میں سرور سے جوڑا جائے گا۔',
          style: TextStyle(color: Colors.black54, fontSize: 12),
        ),
      ],
    );
  }

  Widget room(String name) {
    return Container(
      width: 135,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: rose),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CircleAvatar(
            backgroundColor: rose,
            child: Icon(Icons.person, color: black),
          ),
          const Spacer(),
          Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
          const Text('LIVE', style: TextStyle(color: pink)),
        ],
      ),
    );
  }

  Widget feature(IconData icon, String title, String subtitle) {
    return InkWell(
      onTap: () => showMessage(title),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: rose),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: pink, size: 28),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(
              color: black, fontWeight: FontWeight.bold)),
            Text(subtitle, style: const TextStyle(
              color: Colors.black54, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget simplePage(String title, IconData icon) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 60, color: pink),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(
            fontSize: 24, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
