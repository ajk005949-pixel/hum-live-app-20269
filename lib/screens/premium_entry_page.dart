import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../main.dart';

class PremiumEntryPage extends StatefulWidget {
  final String roomId;

  const PremiumEntryPage({super.key, required this.roomId});

  @override
  State<PremiumEntryPage> createState() => _PremiumEntryPageState();
}

class _PremiumEntryPageState extends State<PremiumEntryPage> {
  static const String _apiBaseUrl = String.fromEnvironment('AGORA_TOKEN_SERVER_URL');
  final _firestore = FirebaseFirestore.instance;
  final nameController = TextEditingController();
  final descriptionController = TextEditingController(
    text: 'Pay the selected coin entry price to enter this premium room.',
  );

  static const List<int> entryPrices = [
    10, 20, 30, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000,
    1500, 2000,
  ];

  int selectedPrice = 100;
  bool premiumEnabled = false;
  bool isLoading = true;
  bool isSaving = false;

  DocumentReference<Map<String, dynamic>> get _roomRef =>
      _firestore.collection('live_rooms').doc(widget.roomId);

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final snapshot = await _roomRef.get();
      final data = snapshot.data();
      if (data != null && mounted) {
        nameController.text =
            (data['premiumRoomName'] ?? data['title'] ?? 'Premium Room').toString();
        descriptionController.text =
            (data['premiumRoomDescription'] ??
                    'Pay the selected coin entry price to enter this premium room.')
                .toString();
        final price = data['premiumEntryPrice'];
        setState(() {
          premiumEnabled = data['premiumEntryEnabled'] == true;
          if (price is int && entryPrices.contains(price)) selectedPrice = price;
        });
      }
    } catch (error) {
      _showMessage('Could not load Premium Room settings.');
      debugPrint('Premium settings load error: $error');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    final roomName = nameController.text.trim();
    final description = descriptionController.text.trim();
    if (roomName.isEmpty || roomName.length > 50) {
      _showMessage('Room name must contain 1 to 50 characters.');
      return;
    }
    if (description.length > 160) {
      _showMessage('Description must be 160 characters or less.');
      return;
    }
    if (isSaving) return;
    setState(() => isSaving = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Please sign in again.');
      final token = await user.getIdToken(true);
      if (token == null) throw Exception('Please sign in again.');
      final base = _apiBaseUrl.trim().replaceFirst(RegExp(r'/+
      _showMessage('Premium Room settings saved successfully.');
    } on FirebaseException catch (error) {
      debugPrint('Premium settings save error: ${error.code} ${error.message}');
      _showMessage(error.code == 'permission-denied'
          ? 'Only the host can change these room settings.'
          : 'Could not save settings. Please try again.');
    } catch (error) {
      debugPrint('Premium settings save error: $error');
      _showMessage('Could not save settings. Please try again.');
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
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
        title: const Text('Premium Room Settings',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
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
                        Icon(Icons.workspace_premium, color: humGold, size: 52),
                        SizedBox(height: 10),
                        Text('PREMIUM LIVE ROOM',
                            style: TextStyle(color: Colors.white,
                                fontSize: 22, fontWeight: FontWeight.bold)),
                        SizedBox(height: 6),
                        Text('Set one exact coin price for this room.',
                            style: TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text('Room Name',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameController,
                    maxLength: 50,
                    decoration: const InputDecoration(hintText: 'Premium Room'),
                  ),
                  const SizedBox(height: 12),
                  const Text('Room Description',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: descriptionController,
                    maxLength: 160,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        hintText: 'Describe your premium room'),
                  ),
                  const SizedBox(height: 18),
                  const Text('Choose Entry Price',
                      style: TextStyle(fontSize: 19,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('Viewers will see only the price you select.',
                      style: TextStyle(color: Colors.black54)),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: entryPrices.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1.4,
                    ),
                    itemBuilder: (context, index) {
                      final price = entryPrices[index];
                      final selected = selectedPrice == price;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => selectedPrice = price),
                        child: Container(
                          decoration: BoxDecoration(
                            color: selected ? humPink : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: selected ? humGold : Colors.black12,
                                width: selected ? 2 : 1),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.monetization_on,
                                  color: selected ? Colors.white : humPink),
                              const SizedBox(height: 4),
                              Text('$price Coins',
                                  style: TextStyle(
                                    color: selected ? Colors.white : Colors.black,
                                    fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: SwitchListTile(
                      activeColor: humPink,
                      title: const Text('Enable Premium Entry',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text(
                          'Turn the entry price requirement on or off.'),
                      value: premiumEnabled,
                      onChanged: (value) =>
                          setState(() => premiumEnabled = value),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14)),
                    child: Column(
                      children: [
                        const Text('Selected Room Entry Price',
                            style: TextStyle(color: Colors.black54)),
                        const SizedBox(height: 6),
                        Text('$selectedPrice Coins',
                            style: const TextStyle(color: humPink,
                                fontSize: 27, fontWeight: FontWeight.bold)),
                        Text(premiumEnabled
                            ? 'Premium entry is enabled'
                            : 'Premium entry is disabled'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: isSaving ? null : _saveSettings,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: humPink,
                        foregroundColor: Colors.white,
                      ),
                      child: isSaving
                          ? const SizedBox(width: 20, height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Text('Save Premium Room Settings',
                              style: TextStyle(fontSize: 16,
                                  fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'This saves the host settings to the live room. Coin deduction and viewer access must still be verified by the secure server before paid entry is enabled.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ),
    );
  }
}
), '');
      if (base.isEmpty) throw Exception('Premium Room server is not configured.');
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
      try {
        final request = await client.postUrl(Uri.parse('$base/api/premium-room/settings'));
        request.headers
          ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
          ..contentType = ContentType.json;
        request.write(jsonEncode({
          'roomId': widget.roomId,
          'enabled': premiumEnabled,
          'coinPrice': selectedPrice,
          'roomName': roomName,
          'description': description,
        }));
        final response = await request.close().timeout(const Duration(seconds: 25));
        final raw = await response.transform(utf8.decoder).join();
        final result = jsonDecode(raw);
        if (result is! Map<String, dynamic>) throw Exception('Invalid settings response.');
        if (response.statusCode != 200 || result['ok'] != true) {
          throw Exception((result['error'] ?? 'Could not save Premium Room settings.').toString());
        }
      } finally {
        client.close(force: true);
      }
      _showMessage('Premium Room settings saved successfully.');
    } on FirebaseException catch (error) {
      debugPrint('Premium settings save error: ${error.code} ${error.message}');
      _showMessage(error.code == 'permission-denied'
          ? 'Only the host can change these room settings.'
          : 'Could not save settings. Please try again.');
    } catch (error) {
      debugPrint('Premium settings save error: $error');
      _showMessage('Could not save settings. Please try again.');
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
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
        title: const Text('Premium Room Settings',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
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
                        Icon(Icons.workspace_premium, color: humGold, size: 52),
                        SizedBox(height: 10),
                        Text('PREMIUM LIVE ROOM',
                            style: TextStyle(color: Colors.white,
                                fontSize: 22, fontWeight: FontWeight.bold)),
                        SizedBox(height: 6),
                        Text('Set one exact coin price for this room.',
                            style: TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text('Room Name',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameController,
                    maxLength: 50,
                    decoration: const InputDecoration(hintText: 'Premium Room'),
                  ),
                  const SizedBox(height: 12),
                  const Text('Room Description',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: descriptionController,
                    maxLength: 160,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        hintText: 'Describe your premium room'),
                  ),
                  const SizedBox(height: 18),
                  const Text('Choose Entry Price',
                      style: TextStyle(fontSize: 19,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('Viewers will see only the price you select.',
                      style: TextStyle(color: Colors.black54)),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: entryPrices.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1.4,
                    ),
                    itemBuilder: (context, index) {
                      final price = entryPrices[index];
                      final selected = selectedPrice == price;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => selectedPrice = price),
                        child: Container(
                          decoration: BoxDecoration(
                            color: selected ? humPink : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: selected ? humGold : Colors.black12,
                                width: selected ? 2 : 1),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.monetization_on,
                                  color: selected ? Colors.white : humPink),
                              const SizedBox(height: 4),
                              Text('$price Coins',
                                  style: TextStyle(
                                    color: selected ? Colors.white : Colors.black,
                                    fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: SwitchListTile(
                      activeColor: humPink,
                      title: const Text('Enable Premium Entry',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text(
                          'Turn the entry price requirement on or off.'),
                      value: premiumEnabled,
                      onChanged: (value) =>
                          setState(() => premiumEnabled = value),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14)),
                    child: Column(
                      children: [
                        const Text('Selected Room Entry Price',
                            style: TextStyle(color: Colors.black54)),
                        const SizedBox(height: 6),
                        Text('$selectedPrice Coins',
                            style: const TextStyle(color: humPink,
                                fontSize: 27, fontWeight: FontWeight.bold)),
                        Text(premiumEnabled
                            ? 'Premium entry is enabled'
                            : 'Premium entry is disabled'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: isSaving ? null : _saveSettings,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: humPink,
                        foregroundColor: Colors.white,
                      ),
                      child: isSaving
                          ? const SizedBox(width: 20, height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Text('Save Premium Room Settings',
                              style: TextStyle(fontSize: 16,
                                  fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'This saves the host settings to the live room. Coin deduction and viewer access must still be verified by the secure server before paid entry is enabled.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ),
    );
  }
}
