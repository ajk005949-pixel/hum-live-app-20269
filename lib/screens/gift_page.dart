import 'dart:math';

import 'package:flutter/material.dart';

import '../main.dart';
import '../models/hum_live_gift_catalog.dart';
import '../services/hum_live_wallet_api.dart';

/// Sends gifts only through the authenticated, server-authoritative Worker API.
/// Coin prices, receiver identity, balance checks and revenue allocation are
/// validated by the server; this screen never edits Firestore wallet balances.
class GiftPage extends StatefulWidget {
  final String roomId;

  const GiftPage({super.key, required this.roomId});

  @override
  State<GiftPage> createState() => _GiftPageState();
}

class _GiftPageState extends State<GiftPage> {
  late final HumLiveWalletApi _walletApi;
  HumLiveWalletBalance? _balance;
  final Map<String, String> _pendingKeys = {};
  String? _sendingGiftId;
  String? _message;
  bool _loadingBalance = true;
  String _selectedCategory = 'Popular';

  static const List<String> _giftCategories = [
    'Popular', 'Lucky', 'Luxury', 'Royal',
  ];

  @override
  void initState() {
    super.initState();
    _walletApi = HumLiveWalletApi();
    _loadBalance();
  }

  Future<void> _loadBalance() async {
    try {
      final balance = await _walletApi.fetchBalance();
      if (!mounted) return;
      setState(() {
        _balance = balance;
        _message = null;
        _loadingBalance = false;
      });
    } on HumLiveApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message;
        _loadingBalance = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Could not load your wallet balance.';
        _loadingBalance = false;
      });
    }
  }

  String _newIdempotencyKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(24, (_) => random.nextInt(256));
    return bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> _sendGift(HumLiveGift gift) async {
    if (_sendingGiftId != null) return;
    final key = _pendingKeys.putIfAbsent(gift.id, _newIdempotencyKey);
    setState(() {
      _sendingGiftId = gift.id;
      _message = null;
    });
    try {
      final receipt = await _walletApi.sendGift(
        roomId: widget.roomId,
        giftId: gift.id,
        idempotencyKey: key,
      );
      _pendingKeys.remove(gift.id);
      if (!mounted) return;
      setState(() {
        _balance = HumLiveWalletBalance(
          coinBalance: receipt.remainingCoinBalance,
          totalCoinsPurchased: _balance?.totalCoinsPurchased ?? 0,
          totalCoinsSpent: (_balance?.totalCoinsSpent ?? 0) + receipt.coinPrice,
        );
        _message = '${receipt.giftName} sent successfully.';
      });
    } on HumLiveApiException catch (error) {
      if (!mounted) return;
      setState(() => _message = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Gift result is uncertain. Retry safely; do not create a new request.';
      });
    } finally {
      if (mounted) setState(() => _sendingGiftId = null);
    }
  }

  @override
  void dispose() {
    _walletApi.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gifts = HumLiveGiftCatalog.sorted
        .where((gift) => gift.category == _selectedCategory)
        .toList(growable: false);
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Send a Gift', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [humPink, humGold],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.account_balance_wallet, color: Colors.white, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Available Coins', style: TextStyle(color: Colors.white70)),
                      Text(
                        _loadingBalance ? 'Loading…' : (_balance?.coinBalance.toString() ?? 'Unavailable'),
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _loadingBalance ? null : _loadBalance,
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  tooltip: 'Refresh balance',
                ),
              ],
            ),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                _message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _message!.contains('successfully') ? Colors.green.shade800 : Colors.red.shade700,
                  fontSize: 12,
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Choose a Gift', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              scrollDirection: Axis.horizontal,
              itemCount: _giftCategories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = _giftCategories[index];
                final selected = _selectedCategory == category;
                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: humPink.withOpacity(0.16),
                  backgroundColor: Colors.white,
                  side: BorderSide(color: selected ? humPink : Colors.black12),
                  labelStyle: TextStyle(
                    color: selected ? humPink : Colors.black87,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                  onSelected: (_) => setState(() => _selectedCategory = category),
                );
              },
            ),
          ),
          Expanded(
            child: gifts.isEmpty
                ? Center(
                    child: Text('More $_selectedCategory gifts coming soon.',
                        style: const TextStyle(color: Colors.black54)),
                  )
                : GridView.builder(
              padding: const EdgeInsets.all(10),
              itemCount: gifts.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 9,
                mainAxisSpacing: 9,
                childAspectRatio: 0.78,
              ),
              itemBuilder: (context, index) {
                final gift = gifts[index];
                final sending = _sendingGiftId == gift.id;
                final canSend = !_loadingBalance &&
                    _balance != null &&
                    gift.available &&
                    _balance!.coinBalance >= gift.coinPrice &&
                    _sendingGiftId == null;
                return Card(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(gift.emoji, style: const TextStyle(fontSize: 32)),
                        const SizedBox(height: 4),
                        Text(
                          gift.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                        ),
                        Text(gift.category, style: const TextStyle(fontSize: 9, color: Colors.black54)),
                        Text(
                          gift.available ? '${gift.coinPrice} Coins' : 'Price pending',
                          style: TextStyle(fontSize: 11, color: gift.available ? Colors.black87 : Colors.black54),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          width: double.infinity,
                          height: 30,
                          child: FilledButton(
                            onPressed: canSend ? () => _sendGift(gift) : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: humPink,
                              padding: EdgeInsets.zero,
                            ),
                            child: sending
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : Text(gift.available ? 'Send' : 'Coming Soon', style: const TextStyle(fontSize: 10)),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.all(10),
            child: const Text(
              'Gift payments are verified by HUM LIVE secure servers. Your coins are deducted only after the transaction succeeds.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}
