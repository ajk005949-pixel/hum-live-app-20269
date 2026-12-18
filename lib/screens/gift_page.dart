import 'dart:math';

import 'package:flutter/material.dart';

import '../main.dart';
import '../models/hum_live_gift_catalog.dart';
import '../services/hum_live_wallet_api.dart';

/// Gift catalogue connected to the trusted, server-authoritative wallet API.
class GiftPage extends StatefulWidget {
  final String roomId;

  const GiftPage({super.key, required this.roomId});

  @override
  State<GiftPage> createState() => _GiftPageState();
}

class _GiftPageState extends State<GiftPage> {
  late final HumLiveWalletApi _api;
  HumLiveWalletBalance? _balance;
  bool _loadingBalance = true;
  String? _balanceError;
  String? _sendingGiftId;
  final Map<String, String> _pendingIdempotencyKeys = {};

  @override
  void initState() {
    super.initState();
    _api = HumLiveWalletApi();
    _loadBalance();
  }

  Future<void> _loadBalance() async {
    if (!mounted) return;
    setState(() {
      _loadingBalance = true;
      _balanceError = null;
    });
    try {
      final balance = await _api.fetchBalance();
      if (!mounted) return;
      setState(() => _balance = balance);
    } on HumLiveApiException catch (error) {
      if (!mounted) return;
      setState(() => _balanceError = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _balanceError = 'Could not load your wallet balance.');
    } finally {
      if (mounted) setState(() => _loadingBalance = false);
    }
  }

  String _idempotencyKeyFor(String giftId) {
    return _pendingIdempotencyKeys.putIfAbsent(giftId, () {
      final random = Random.secure();
      return 'gift-${DateTime.now().microsecondsSinceEpoch}-${random.nextInt(1 << 32)}';
    });
  }

  Future<void> _sendGift(HumLiveGift gift) async {
    if (_sendingGiftId != null) return;
    setState(() => _sendingGiftId = gift.id);
    try {
      final receipt = await _api.sendGift(
        roomId: widget.roomId,
        giftId: gift.id,
        idempotencyKey: _idempotencyKeyFor(gift.id),
      );
      _pendingIdempotencyKeys.remove(gift.id);
      if (!mounted) return;
      setState(() {
        _balance = HumLiveWalletBalance(
          coinBalance: receipt.remainingCoinBalance,
          totalCoinsPurchased: _balance?.totalCoinsPurchased ?? 0,
          totalCoinsSpent: (_balance?.totalCoinsSpent ?? 0) + receipt.coinPrice,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${receipt.giftName} sent successfully. '
            '${receipt.remainingCoinBalance} coins remaining.',
          ),
        ),
      );
    } on HumLiveApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
      // Keep the same idempotency key after an uncertain network result.
      // Retrying this gift therefore cannot debit the wallet twice.
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gift could not be confirmed. Retry safely.')),
      );
    } finally {
      if (mounted) setState(() => _sendingGiftId = null);
    }
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gifts = HumLiveGiftCatalog.sorted;
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('HUM LIVE Gifts',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        actions: [
          IconButton(
            tooltip: 'Refresh wallet balance',
            onPressed: _loadingBalance ? null : _loadBalance,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(18),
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
                const Icon(Icons.card_giftcard, color: Colors.white, size: 38),
                const SizedBox(height: 7),
                const Text('Your HUM LIVE Coins',
                    style: TextStyle(color: Colors.white, fontSize: 16)),
                const SizedBox(height: 5),
                Text(
                  _balance != null
                      ? '${_balance!.coinBalance} Coins'
                      : _loadingBalance
                          ? 'Loading balance...'
                          : 'Balance unavailable',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (_balanceError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_balanceError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Choose a Gift',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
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
                final sending = _sendingGiftId == gift.id;
                final disabled = _balance == null ||
                    _balance!.coinBalance < gift.coinPrice ||
                    _sendingGiftId != null;
                return Card(
                  color: Colors.white,
                  elevation: 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Colors.black12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 5, vertical: 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(gift.emoji,
                            style: const TextStyle(fontSize: 34)),
                        const SizedBox(height: 5),
                        Text(gift.name,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            )),
                        const SizedBox(height: 4),
                        Text('${gift.coinPrice} Coins',
                            style: const TextStyle(
                                color: Colors.black87,
                                fontWeight: FontWeight.w600,
                                fontSize: 11)),
                        const SizedBox(height: 5),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: disabled ? null : () => _sendGift(gift),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: humPink,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 7),
                            ),
                            child: sending
                                ? const SizedBox(
                                    height: 16,
                                    width: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text('Send',
                                    style: TextStyle(fontSize: 11)),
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
            padding: const EdgeInsets.fromLTRB(16, 9, 16, 14),
            color: Colors.white,
            child: const Text(
              'Gifts are charged only after the secure server verifies your balance and the live room. Gift price and revenue shares are calculated on the server.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}
