
import 'package:flutter/material.dart';

import 'package:flutter/material.dart';

void main() {
  runApp(const HumLiveApp());
}

const Color softWhite = Color(0xFFFFF5FA);
const Color rosePink = Color(0xFFF5A6CC);
const Color deepPink = Color(0xFFD94391);
const Color blackText = Color(0xFF171717);

class HumLiveApp extends StatefulWidget {
  const HumLiveApp({super.key});

  @override
  State<HumLiveApp> createState() => _HumLiveAppState();
}

class _HumLiveAppState extends State<HumLiveApp> {
  bool urdu = false;
  bool loggedIn = false;
  int selectedTab = 0;
  String userName = 'HUM LIVE User';

  String t(String en, String ur) => urdu ? ur : en;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HUM LIVE',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: softWhite,
        colorScheme: ColorScheme.fromSeed(
          seedColor: deepPink,
          surface: softWhite,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: softWhite,
          foregroundColor: blackText,
          elevation: 0,
        ),
      ),
      home: Directionality(
        textDirection: urdu ? TextDirection.rtl : TextDirection.ltr,
        child: loggedIn ? homePage() : loginPage(),
      ),
    );
  }

  Widget loginPage() {
    final nameController = TextEditingController();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'HUM LIVE',
          style: TextStyle(
            color: deepPink,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => setState(() => urdu = !urdu),
            child: Text(urdu ? 'English' : 'اردو'),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(
                Icons.live_tv_rounded,
                size: 90,
                color: deepPink,
              ),
              const SizedBox(height: 15),
              const Text(
                'HUM LIVE',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: deepPink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t('Connect with the world',
                    'دنیا بھر کے لوگوں سے جڑیں'),
                style: const TextStyle(fontSize: 17),
              ),
              const SizedBox(height: 35),
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: t('Your Name', 'آپ کا نام'),
                  prefixIcon: const Icon(Icons.person),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: deepPink,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    if (nameController.text.trim().isNotEmpty) {
                      setState(() {
                        userName = nameController.text.trim();
                        loggedIn = true;
                      });
                    }
                  },
                  child: Text(
                    t('Continue', 'جاری رکھیں'),
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                t('Welcome to HUM LIVE!',
                    'HUM LIVE میں خوش آمدید!'),
                style: const TextStyle(
                  color: deepPink,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget homePage() {
    final pages = [
      homeTab(),
      exploreTab(),
      liveTab(),
      chatTab(),
      profileTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'HUM LIVE',
          style: TextStyle(
            color: deepPink,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () => setState(() => urdu = !urdu),
            icon: const Icon(Icons.language, color: deepPink),
            tooltip: 'Language',
          ),
          IconButton(
            onPressed: () => showMessage(
              t('Notifications coming soon',
                  'نوٹیفکیشن جلد دستیاب ہوں گے'),
            ),
            icon: const Icon(Icons.notifications_none),
          ),
        ],
      ),
      body: pages[selectedTab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedTab,
        backgroundColor: Colors.white,
        indicatorColor: rosePink.withOpacity(0.35),
        onDestinationSelected: (index) {
          setState(() => selectedTab = index);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home, color: deepPink),
            label: t('Home', 'ہوم'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.explore_outlined),
            label: t('Explore', 'دریافت'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.video_call_outlined),
            selectedIcon: const Icon(Icons.video_call, color: deepPink),
            label: t('Go Live', 'لائیو'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.chat_bubble_outline),
            label: t('Chat', 'چیٹ'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            label: t('Profile', 'پروفائل'),
          ),
        ],
      ),
    );
  }

  Widget homeTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [rosePink, deepPink],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('Hello, $userName!', 'خوش آمدید، $userName!'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t('Share your moments with the world',
                    'اپنے لمحات دنیا کے ساتھ شیئر کریں'),
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: () => setState(() => selectedTab = 2),
                icon: const Icon(Icons.videocam),
                label: Text(t('Start Live', 'لائیو شروع کریں')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: deepPink,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        sectionTitle(t('Live Rooms', 'لائیو رومز')),
        const SizedBox(height: 12),
        liveRoom('Music & Fun', '2.4K', Icons.music_note),
        liveRoom('Friends Hangout', '1.8K', Icons.people),
        liveRoom('Talk & Share', '950', Icons.mic),
        const SizedBox(height: 22),
        sectionTitle(t('Your Features', 'آپ کی سہولیات')),
        const SizedBox(height: 12),
        featureGrid(),
      ],
    );
  }

  Widget sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: blackText,
      ),
    );
  }

  Widget liveRoom(String title, String viewers, IconData icon) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: rosePink.withOpacity(0.35),
          child: Icon(icon, color: deepPink),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text('$viewers ${t('viewers', 'ناظرین')}'),
        trailing: const Icon(Icons.play_circle_fill, color: deepPink),
        onTap: () => showMessage(
          t('Live room demo only', 'لائیو روم ابھی ڈیمو ہے'),
        ),
      ),
    );
  }

  Widget featureGrid() {
    final items = [
      [Icons.account_balance_wallet, t('Wallet', 'والٹ')],
      [Icons.workspace_premium, t('Premium', 'پریمیم')],
      [Icons.card_giftcard, t('Gifts', 'گفٹس')],
      [Icons.people, t('Followers', 'فالوورز')],
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 1.7,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemBuilder: (context, index) {
        return Card(
          color: Colors.white,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(items[index][0] as IconData,
                  color: deepPink, size: 30),
              const SizedBox(height: 8),
              Text(
                items[index][1] as String,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget exploreTab() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        sectionTitle(t('Explore HUM LIVE', 'HUM LIVE دریافت کریں')),
        const SizedBox(height: 16),
        const TextField(
          decoration: InputDecoration(
            hintText: 'Search people and live rooms',
            prefixIcon: Icon(Icons.search),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 20),
        liveRoom('Trending Live', '3.2K', Icons.trending_up),
        liveRoom('New Creators', '780', Icons.star),
        liveRoom('Global Community', '1.5K', Icons.public),
      ],
    );
  }

  Widget liveTab() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.video_camera_front,
              size: 85,
              color: deepPink,
            ),
            const SizedBox(height: 18),
            sectionTitle(t('Go Live', 'لائیو جائیں')),
            const SizedBox(height: 10),
            Text(
              t('Share your world with your followers.',
                  'اپنی دنیا فالوورز کے ساتھ شیئر کریں۔'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 25),
            ElevatedButton.icon(
              onPressed: () => showMessage(
                t('Live streaming service will be connected next.',
                    'اصل لائیو سروس اگلے مرحلے میں جوڑی جائے گی۔'),
              ),
              icon: const Icon(Icons.videocam),
              label: Text(t('Start Broadcasting', 'براڈکاسٹ شروع کریں')),
              style: ElevatedButton.styleFrom(
                backgroundColor: deepPink,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 25,
                  vertical: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget chatTab() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.chat, size: 75, color: deepPink),
          const SizedBox(height: 15),
          sectionTitle(t('Messages', 'پیغامات')),
          const SizedBox(height: 8),
          Text(t('Your chats will appear here.',
              'آپ کی چیٹس یہاں نظر آئیں گی۔')),
          const SizedBox(height: 15),
          Text(
            t('Chat service will be connected later.',
                'چیٹ سروس بعد میں جوڑی جائے گی۔'),
            style: const TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget profileTab() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 12),
        const CircleAvatar(
          radius: 48,
          backgroundColor: rosePink,
          child: Icon(Icons.person, size: 55, color: Colors.white),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            userName,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const Center(
          child: Text(
            'HUM ID: 100001',
            style: TextStyle(color: Colors.grey),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            stat(t('Posts', 'پوسٹس'), '0'),
            stat(t('Followers', 'فالوورز'), '0'),
            stat(t('Following', 'فالوونگ'), '0'),
          ],
        ),
        const SizedBox(height: 25),
        profileOption(Icons.edit, t('Edit Profile', 'پروفائل تبدیل کریں'),
            editProfile),
        profileOption(Icons.account_balance_wallet,
            t('My Wallet', 'میرا والٹ'), () => showMessage(
              t('Wallet demo', 'والٹ ڈیمو'),
            )),
        profileOption(Icons.workspace_premium,
            t('Premium Membership', 'پریمیم ممبرشپ'), () => showMessage(
              t('Premium demo', 'پریمیم ڈیمو'),
            )),
        profileOption(
  Icons.settings,
  t('Settings', 'ترتیبات'),
  openSettings,
),
      
        profileOption(Icons.logout, t('Log Out', 'لاگ آؤٹ'), () {
          setState(() {
            loggedIn = false;
            selectedTab = 0;
          });
        }),
      ],
    );
  }

  Widget stat(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(label, style: const TextStyle(color: Colors.grey)),
      ],
    );
  }

  Widget profileOption(
    IconData icon,
    String title,
    VoidCallback action,
  ) {
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: Icon(icon, color: deepPink),
        title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: action,
      ),
    );
  }

  void editProfile() {
    final controller = TextEditingController(text: userName);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('Edit Profile', 'پروفائل تبدیل کریں')),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            labelText: t('Your Name', 'آپ کا نام'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('Cancel', 'منسوخ')),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                setState(() => userName = controller.text.trim());
              }
              Navigator.pop(context);
            },
            child: Text(t('Save', 'محفوظ کریں')),
          ),
        ],
      ),
    );
  }
void openSettings() {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: Text(t('HUM LIVE Settings', 'HUM LIVE ترتیبات')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListTile(
              leading: const Icon(Icons.shield, color: deepPink),
              title: Text(t('Super Owner Control', 'سپر اونر کنٹرول')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                showMessage('Super Owner setup coming next');
              },
            ),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings, color: deepPink),
              title: Text(t('Admin Management', 'ایڈمن مینجمنٹ')),
            ),
            ListTile(
              leading: const Icon(Icons.people, color: deepPink),
              title: Text(t('User Management', 'یوزر مینجمنٹ')),
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_wallet, color: deepPink),
              title: Text(t('Wallet Settings', 'والٹ سیٹنگز')),
            ),
            ListTile(
              leading: const Icon(Icons.card_giftcard, color: deepPink),
              title: Text(t('Gifts & Premium', 'گفٹس اور پریمیم')),
            ),
            ListTile(
              leading: const Icon(Icons.video_call, color: deepPink),
              title: Text(t('Live Settings', 'لائیو سیٹنگز')),
            ),
            ListTile(
              leading: const Icon(Icons.lock, color: deepPink),
              title: Text(t('Security Settings', 'سکیورٹی سیٹنگز')),
            ),
          ],
        ),
      ),
    ),
  );
}
  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
