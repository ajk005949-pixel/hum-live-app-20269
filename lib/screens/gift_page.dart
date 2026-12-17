import 'package:flutter/material.dart';
import '../main.dart';
import '../models/hum_live_gift_catalog.dart';

class GiftPage extends StatefulWidget {
  const GiftPage({super.key});

  @override
  State<GiftPage> createState() => _GiftPageState();
}

class _GiftPageState extends State<GiftPage> {
  // Demo balance only. Real coins must come from a trusted Firebase backend.
  int coins = 1000;
  String? selectedGiftId;

  void sendGift(HumLiveGift gift) {
    if (coins < gift.coinPrice) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Not enough demo coins!')),
      );
      return;
    }

    setState(() {
      coins -= gift.coinPrice;
      selectedGiftId = gift.id;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${gift.name} demo gift selected! Remaining demo balance: $coins coins. '
          'No real gift was sent.',
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gifts = HumLiveGiftCatalog.sorted;
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('HUM LIVE Gifts', style: TextStyle(fontWeight: FontWeight.bold)),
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
                const Icon(Icons.monetization_on, color: Colors.white, size: 42),
                const SizedBox(height: 8),
                const Text('Your Demo Gift Coins', style: TextStyle(color: Colors.white, fontSize: 17)),
                const SizedBox(height: 5),
                Text('$coins Coins', style: const TextStyle(
                  color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold,
                )),
                const SizedBox(height: 8),
                const Text('Demo balance only', style: TextStyle(color: Colors.white, fontSize: 12)),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Choose Your Gift', style: TextStyle(
                color: Colors.black, fontSize: 20, fontWeight: FontWeight.bold,
              )),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: gifts.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.78,
              ),
              itemBuilder: (context, index) {
                final gift = gifts[index];
                final isSelected = selectedGiftId == gift.id;
                return Card(
                  color: Colors.white,
                  elevation: isSelected ? 4 : 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: isSelected ? humPink : Colors.black12,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => setState(() => selectedGiftId = gift.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(gift.emoji, style: const TextStyle(fontSize: 36)),
                          const SizedBox(height: 5),
                          Text(gift.name, textAlign: TextAlign.center, maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 12)),
                          const SizedBox(height: 4),
                          Text('${gift.coinPrice} Coins', style: const TextStyle(
                            color: Colors.black87, fontWeight: FontWeight.w600, fontSize: 11,
                          )),
                          const SizedBox(height: 5),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: humPink,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                minimumSize: const Size(0, 32),
                              ),
                              onPressed: () => sendGift(gift),
                              child: const Text('Demo Send', style: TextStyle(fontSize: 10)),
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
