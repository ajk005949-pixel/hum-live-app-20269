

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../main.dart';

class PremiumEntryPage extends StatefulWidget {
  const PremiumEntryPage({super.key});

  @override
  State<PremiumEntryPage> createState() => _PremiumEntryPageState();
}

class _PremiumEntryPageState extends State<PremiumEntryPage> {
  final TextEditingController nameController =
      TextEditingController(text: 'Premium Room');

  final TextEditingController descriptionController =
      TextEditingController(
    text: 'Send a gift to enter this premium room.',
  );

  final List<int> giftPrices = [
    10,
    20,
    30,
    50,
    100,
    200,
    300,
    400,
    500,
    600,
    700,
    800,
    900,
    1000,
    1500,
    2000,
  ];

  int selectedPrice = 100;
  bool premiumEnabled = true;
  bool _saving = false;
  bool _loadingSettings = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loadingSettings = false);
      return;
    }

    try {
      final activeRooms = await FirebaseFirestore.instance
          .collection('live_rooms')
          .where('hostUid', isEqualTo: user.uid)
          .where('status', isEqualTo: 'live')
          .limit(1)
          .get();

      if (!mounted) return;
      if (activeRooms.docs.isNotEmpty) {
        final data = activeRooms.docs.first.data();
        final savedPrice = data['premiumEntryPrice'];
        setState(() {
          nameController.text =
              (data['premiumRoomName'] ?? nameController.text).toString();
          descriptionController.text =
              (data['premiumRoomDescription'] ?? descriptionController.text)
                  .toString();
          premiumEnabled = data['isPremiumEnabled'] == true;
          if (savedPrice is num && giftPrices.contains(savedPrice.toInt())) {
            selectedPrice = savedPrice.toInt();
          }
          _loadingSettings = false;
        });
      } else {
        setState(() => _loadingSettings = false);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingSettings = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load saved premium settings.')),
      );
      debugPrint('Load premium room settings error: $error');
    }
  }

  Future<void> _saveSettings() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to save room settings.')),
      );
      return;
    }

    final roomName = nameController.text.trim();
    if (roomName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a room name.')),
      );
      return;
    }
    if (_saving) return;

    setState(() => _saving = true);
    try {
      final activeRooms = await FirebaseFirestore.instance
          .collection('live_rooms')
          .where('hostUid', isEqualTo: user.uid)
          .where('status', isEqualTo: 'live')
          .limit(1)
          .get();

      if (activeRooms.docs.isEmpty) {
        throw StateError(
          'Start your live room before saving premium entry settings.',
        );
      }

      await activeRooms.docs.first.reference.update({
        'isPremiumEnabled': premiumEnabled,
        'premiumEntryPrice': premiumEnabled ? selectedPrice : 0,
        'premiumRoomName': roomName,
        'premiumRoomDescription': descriptionController.text.trim(),
        'premiumSettingsUpdatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Premium room settings saved.')),
      );
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not save settings: ${error.message ?? error.code}',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save premium room settings.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'Premium Gift Entry',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Colors.black, humPink, humGold],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.workspace_premium,
                    color: humGold,
                    size: 55,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'PREMIUM ROOM',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Gift Required For Entry',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            const Text(
              'Room Name',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),

            TextField(
              controller: nameController,
              maxLength: 60,
              decoration: InputDecoration(
                hintText: 'Enter room name',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 18),

            const Text(
              'Room Description',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),

            TextField(
              controller: descriptionController,
              maxLength: 300,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Describe your premium room',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 22),

            const Text(
              'Select Entry Gift Price',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),

            const Text(
              'Choose how many coins a visitor must gift to enter.',
              style: TextStyle(color: Colors.black54),
            ),

            const SizedBox(height: 14),

            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: giftPrices.length,
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.35,
              ),
              itemBuilder: (context, index) {
                final price = giftPrices[index];
                final selected = selectedPrice == price;

                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    setState(() {
                      selectedPrice = price;
                    });
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: selected ? humPink : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? humGold : Colors.black12,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.card_giftcard,
                          color: selected ? Colors.white : humPink,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '$price Coins',
                          style: TextStyle(
                            color: selected ? Colors.white : Colors.black,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 18),

            Card(
              child: SwitchListTile(
                activeThumbColor: humPink,
                title: const Text(
                  'Enable Premium Entry',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'Turn gift entry on or off for your room.',
                ),
                value: premiumEnabled,
                onChanged: (value) {
                  setState(() {
                    premiumEnabled = value;
                  });
                },
              ),
            ),

            const SizedBox(height: 15),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  const Text(
                    'Selected Entry Gift',
                    style: TextStyle(color: Colors.black54),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$selectedPrice Coins',
                    style: const TextStyle(
                      color: humPink,
                      fontSize: 27,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    premiumEnabled
                        ? 'Premium entry is enabled'
                        : 'Premium entry is disabled',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: humPink,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _saving || _loadingSettings ? null : _saveSettings,
                child: _saving || _loadingSettings
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Save Premium Entry Settings',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),

            const SizedBox(height: 14),

            const Text(
              'These settings are saved to your active live room. '
              'Paid entry and viewer access unlock remain disabled until '
              'server-verified coin payment is connected.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
