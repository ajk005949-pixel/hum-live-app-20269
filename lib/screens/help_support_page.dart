import 'package:flutter/material.dart';

import '../main.dart';

class HelpSupportPage extends StatefulWidget {
  const HelpSupportPage({super.key});

  @override
  State<HelpSupportPage> createState() => _HelpSupportPageState();
}

class _HelpSupportPageState extends State<HelpSupportPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  static const List<Map<String, String>> _faqs = [
    {
      'question': 'I cannot sign in. What should I do?',
      'answer': 'Check your internet connection and confirm that you entered the correct email and password. If you forgot your password, open Settings > Privacy & Security and request a password-reset email.',
    },
    {
      'question': 'How do I protect my account?',
      'answer': 'Use a unique password, verify your email address, and never share your password, verification code, or one-time password with anyone. HUM LIVE support will never need your password or OTP.',
    },
    {
      'question': 'Why is my coin recharge unavailable?',
      'answer': 'Secure recharge is not enabled until a payment provider and verified server-side payment confirmation are configured. Do not send money to anyone claiming to recharge your account manually.',
    },
    {
      'question': 'How do gifts and streamer earnings work?',
      'answer': 'Gift prices and revenue allocation must be verified by the HUM LIVE server. A successful animation or button tap alone is not proof that a wallet transaction was completed.',
    },
    {
      'question': 'Why can I not open a live room or join as a guest?',
      'answer': 'Make sure your internet connection is stable and that camera and microphone permissions are enabled when you are hosting or joining as a guest. Viewers do not need to publish camera or microphone audio.',
    },
    {
      'question': 'How can I request account deletion?',
      'answer': 'Secure account deletion is not available yet. Your account has not been deleted. The process must verify your identity and safely preserve required financial audit records.',
    },
    {
      'question': 'What information should I include when reporting a problem?',
      'answer': 'Describe the screen, the button you tapped, what you expected, what actually happened, and the approximate time. Do not include your password, OTP, payment card number, or private keys.',
    },
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final filtered = _faqs.where((item) {
      return item['question']!.toLowerCase().contains(query) ||
          item['answer']!.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Help & Support',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: humPink,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [humPink, humGold]),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.support_agent, color: Colors.white, size: 38),
                SizedBox(height: 10),
                Text('How can we help?',
                    style: TextStyle(color: Colors.white, fontSize: 22,
                        fontWeight: FontWeight.bold)),
                SizedBox(height: 5),
                Text('Find answers to common HUM LIVE questions.',
                    style: TextStyle(color: Colors.white)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search help topics',
              prefixIcon: const Icon(Icons.search, color: humPink),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text('Frequently Asked Questions',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Text('No help topics match your search. Try another word.'),
              ),
            )
          else
            ...filtered.map((item) => Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ExpansionTile(
                    leading: const Icon(Icons.help_outline, color: humPink),
                    title: Text(item['question']!,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    childrenPadding:
                        const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(item['answer']!)],
                  ),
                )),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: const Text(
              'Support contact details are not configured in this project yet. This page provides verified in-app guidance only; it does not submit a support ticket. Never share your password, OTP, or payment secrets.',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
