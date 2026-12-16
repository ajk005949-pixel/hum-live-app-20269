
import 'package:flutter/material.dart';
import '../main.dart';

class GiftPage extends StatefulWidget {
  const GiftPage({super.key});

  @override
  State<GiftPage> createState() => _GiftPageState();
}

class _GiftPageState extends State<GiftPage> {
  // Demo balance only. Real coins must come from secure Firebase backend.
  int coins = 1000;
  int selectedGift = -1;

  final List<Map<String, dynamic>> gifts = [
    {'name': 'Heart', 'emoji': '❤️', 'price': 10},
    {'name': 'Rose', 'emoji': '🌹', 'price': 20},
    {'name': 'Star', 'emoji': '⭐', 'price': 30},
    {'name': 'Cake', 'emoji': '🎂', 'price': 50},
    {'name': 'Diamond', 'emoji': '💎', 'price': 100},
    {'name': 'Crown', 'emoji': '👑', 'price': 200},
    {'name': 'Car', 'emoji': '🚗', 'price': 300},
    {'name': 'Rocket', 'emoji': '🚀', 'price': 500},
    {'name': 'Lion', 'emoji': '🦁', 'price': 700},
    {'name': 'Castle', 'emoji': '🏰', 'price': 1000},
  ];

  void sendGift(int index) {
    final gift = gifts[index];
    final price = gift['price'] as int;

    if (coins < price) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Not enough demo coins!'),
        ),
      );
      return;
    }

    setState(() {
      coins -= price;
      selectedGift = index;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${gift['name']} demo gift selected! '
          'Remaining demo balance: $coins coins. '
          'No real gift was sent.',
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'HUM LIVE Gifts',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [humPink, humGold],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.card_giftcard,
                  color: Colors.white,
                  size: 40,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your Demo Gift Coins',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '$coins Coins',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Demo balance only',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Choose Your Gift',
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: gifts.length,
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1,
              ),
              itemBuilder: (context, index) {
                final gift = gifts[index];
                final isSelected = selectedGift == index;
                final price = gift['price'] as int;

                return Card(
                  color: isSelected
                      ? humLightPink
                      : Colors.white,
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: isSelected
                          ? humPink
                          : Colors.black12,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      setState(() {
                        selectedGift = index;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        mainAxisAlignment:
                            MainAxisAlignment.center,
                        children: [
                          Text(
                            gift['emoji'] as String,
                            style: const TextStyle(fontSize: 38),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            gift['name'] as String,
                            style: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$price Coins',
                            style: const TextStyle(
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: humPink,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => sendGift(index),
                              child: const Text('Demo Send'),
                            ),
                          ),
                        ],
                      ),
                    ),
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
