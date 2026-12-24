
import 'package:flutter/material.dart';
import '../main.dart';

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  String selectedPeriod = 'Weekly';
  String selectedCategory = 'Top Users';

  final List<Map<String, dynamic>> users = [
    {
      'name': 'Ali Khan',
      'id': 'HUM1001',
      'coins': 98500,
      'level': 35,
      'country': 'Pakistan',
    },
    {
      'name': 'Sara Noor',
      'id': 'HUM1002',
      'coins': 87200,
      'level': 32,
      'country': 'Pakistan',
    },
    {
      'name': 'Ahmed Raza',
      'id': 'HUM1003',
      'coins': 76400,
      'level': 29,
      'country': 'Pakistan',
    },
    {
      'name': 'Ayesha Malik',
      'id': 'HUM1004',
      'coins': 65100,
      'level': 26,
      'country': 'Pakistan',
    },
    {
      'name': 'Usman Ali',
      'id': 'HUM1005',
      'coins': 52300,
      'level': 23,
      'country': 'Pakistan',
    },
    {
      'name': 'Hina Noor',
      'id': 'HUM1006',
      'coins': 41700,
      'level': 20,
      'country': 'Pakistan',
    },
    {
      'name': 'Bilal Ahmed',
      'id': 'HUM1007',
      'coins': 30900,
      'level': 18,
      'country': 'Pakistan',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text(
          'HUM LIVE Rankings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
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
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.emoji_events,
                    color: humGold,
                    size: 55,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'TOP HUM LIVE STARS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Compete • Shine • Earn Rewards',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            const Text(
              'Ranking Period',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 10),

            Wrap(
              spacing: 8,
              children: ['Daily', 'Weekly', 'Monthly'].map((period) {
                final selected = selectedPeriod == period;

                return ChoiceChip(
                  label: Text(period),
                  selected: selected,
                  selectedColor: humPink,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) {
                    setState(() {
                      selectedPeriod = period;
                    });
                  },
                );
              }).toList(),
            ),

            const SizedBox(height: 20),

            const Text(
              'Ranking Category',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 10),

            DropdownButtonFormField<String>(
              value: selectedCategory,
              isExpanded: true,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              items: [
                'Top Users',
                'Top Streamers',
                'Top Gifters',
                'Top Earners',
              ].map((category) {
                return DropdownMenuItem<String>(
                  value: category,
                  child: Text(category),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    selectedCategory = value;
                  });
                }
              },
            ),

            const SizedBox(height: 22),

            const Text(
              'Top 3 Stars',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 15),

            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _topUser(
                    users[1],
                    '2',
                    105,
                    humPink,
                  ),
                ),
                Expanded(
                  child: _topUser(
                    users[0],
                    '1',
                    135,
                    humGold,
                  ),
                ),
                Expanded(
                  child: _topUser(
                    users[2],
                    '3',
                    90,
                    Colors.brown,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 25),

            Text(
              '$selectedPeriod $selectedCategory',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 10),

            ...users.asMap().entries.map((entry) {
              final index = entry.key;
              final user = entry.value;

              return Card(
                color: Colors.white,
                elevation: 1,
                margin: const EdgeInsets.only(bottom: 9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  leading: CircleAvatar(
                    backgroundColor:
                        index < 3 ? humGold : humPink,
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(
                    user['name'].toString(),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                  subtitle: Text(
                    '${user['id']} • Level ${user['level']}',
                    style: const TextStyle(
                      color: Colors.black54,
                      fontSize: 12,
                    ),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Icon(
                        Icons.monetization_on,
                        color: humGold,
                        size: 18,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _formatCoins(user['coins'] as int),
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),

            const SizedBox(height: 15),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.orange.shade200,
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Colors.orange,
                    size: 20,
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Demo Rankings: Names, levels and coin '
                      'values are sample data only. Daily, Weekly '
                      'and Monthly selections are visual filters '
                      'for now. Real rankings and rewards will '
                      'require verified server records.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 15),
          ],
        ),
      ),
    );
  }

  Widget _topUser(
    Map<String, dynamic> user,
    String rank,
    double height,
    Color color,
  ) {
    return Column(
      children: [
        CircleAvatar(
          radius: 27,
          backgroundColor: color,
          child: const Icon(
            Icons.person,
            color: Colors.white,
            size: 30,
          ),
        ),

        const SizedBox(height: 7),

        Text(
          user['name'].toString(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),

        const SizedBox(height: 5),

        Container(
          height: height,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(12),
            ),
          ),
          child: Center(
            child: Text(
              '#$rank',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _formatCoins(int coins) {
    if (coins >= 1000) {
      return '${(coins / 1000).toStringAsFixed(1)}K';
    }

    return coins.toString();
  }
}
