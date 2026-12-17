
import 'package:flutter/material.dart';
import '../main.dart';

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  final List<Map<String, dynamic>> paymentMethods = [
    {
      'name': 'JazzCash',
      'subtitle': 'JazzCash · enter details for this transaction only',
      'icon': Icons.account_balance_wallet,
      'color': Color(0xFFE53935),
    },
    {
      'name': 'Easypaisa',
      'subtitle': 'Easypaisa · enter details for this transaction only',
      'icon': Icons.phone_android,
      'color': Color(0xFF43A047),
    },
    {
      'name': 'Google Play',
      'subtitle': 'Recharge only · Google Play billing',
      'icon': Icons.shop,
      'color': Color(0xFF4285F4),
    },
    {
      'name': 'Visa Debit Card',
      'subtitle': 'Card payment · provider connection required',
      'icon': Icons.credit_card,
      'color': Color(0xFF3949AB),
    },
    {
      'name': 'Bank Account',
      'subtitle': 'Bank transfer · enter details for this transaction only',
      'icon': Icons.account_balance,
      'color': Color(0xFF8E24AA),
    },
  ];

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void openPaymentMethod(String method) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(25),
        ),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.account_balance_wallet,
                size: 55,
                color: humPink,
              ),
              const SizedBox(height: 15),
              Text(
                method,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'This payment service is not connected yet. '
                'No money will be charged.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.black54,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: humPink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(14),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(
        top: 22,
        bottom: 12,
      ),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.black,
        ),
      ),
    );
  }

  Widget paymentTile(Map<String, dynamic> method) {
    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 7,
        ),
        leading: CircleAvatar(
          backgroundColor:
              (method['color'] as Color).withOpacity(0.12),
          child: Icon(
            method['icon'] as IconData,
            color: method['color'] as Color,
          ),
        ),
        title: Text(
          method['name'] as String,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(method['subtitle'] as String),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 16,
          color: humPink,
        ),
        onTap: () {
          openPaymentMethod(method['name'] as String);
        },
      ),
    );
  }

  Widget walletAction({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
      ),
      child: ListTile(
        leading: Icon(
          icon,
          color: humPink,
          size: 27,
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 16,
        ),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'My Wallet',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        backgroundColor: humLightPink,
        elevation: 0,
        iconTheme: const IconThemeData(
          color: humPink,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(23),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  humPink,
                  Color(0xFFE878AD),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet,
                      color: Colors.white,
                      size: 28,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'HUM LIVE WALLET',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 25),
                const Text(
                  'Available Balance',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Not Connected',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Your real wallet balance will appear '
                  'after secure wallet connection.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          sectionTitle('Recharge Wallet'),

          const Text(
            'Select your preferred payment method:',
            style: TextStyle(
              color: Colors.black54,
            ),
          ),

          const SizedBox(height: 12),

          for (final method in paymentMethods)
            paymentTile(method),

          sectionTitle('Wallet Activities'),

          walletAction(
            icon: Icons.history,
            title: 'Transaction History',
            subtitle: 'Recharge and payment records',
            onTap: () {
              showMessage(
                'Transaction History is not connected yet.',
              );
            },
          ),

          walletAction(
            icon: Icons.account_balance_wallet,
            title: 'My Earnings',
            subtitle: 'View your earnings',
            onTap: () {
              showMessage(
                'Earnings feature is not connected yet.',
              );
            },
          ),

          walletAction(
            icon: Icons.card_giftcard,
            title: 'Gift History',
            subtitle: 'View sent and received gifts',
            onTap: () {
              showMessage(
                'Gift History is coming soon.',
              );
            },
          ),

          walletAction(
            icon: Icons.money,
            title: 'Withdraw Money',
            subtitle: 'Choose a supported payout method; no details are saved',
            onTap: () {
              showMessage(
                'Withdrawal service is not connected yet.',
              );
            },
          ),

          walletAction(
            icon: Icons.receipt_long,
            title: 'Withdrawal History',
            subtitle: 'View your withdrawal records',
            onTap: () {
              showMessage(
                'Withdrawal History is coming soon.',
              );
            },
          ),

          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: humPink.withOpacity(0.25),
              ),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  color: humPink,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Payment gateways and secure wallet '
                    'backend are not connected yet. '
                    'No real recharge, payment, or withdrawal '
                    'will take place at this stage.',
                    style: TextStyle(
                      color: Colors.black54,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 25),

          const Center(
            child: Text(
              'HUM LIVE WALLET',
              style: TextStyle(
                color: humPink,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
