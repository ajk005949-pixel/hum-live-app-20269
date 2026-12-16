
import 'package:flutter/material.dart';
import '../main.dart';

class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key});

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  final TextEditingController searchController =
      TextEditingController();

  String selectedCategory = 'All';

  final List<Map<String, dynamic>> users = [
    {
      'name': 'Ali Khan',
      'country': 'Pakistan',
      'category': 'Popular',
      'followers': '12.5K',
      'level': '25',
      'online': true,
      'isHot': true,
    },
    {
      'name': 'Sara Malik',
      'country': 'Pakistan',
      'category': 'Music',
      'followers': '8.2K',
      'level': '18',
      'online': true,
      'isHot': false,
    },
    {
      'name': 'Ahmed Raza',
      'country': 'UAE',
      'category': 'Gaming',
      'followers': '15K',
      'level': '30',
      'online': false,
      'isHot': false,
    },
    {
      'name': 'Ayesha Noor',
      'country': 'India',
      'category': 'Popular',
      'followers': '20K',
      'level': '35',
      'online': true,
      'isHot': true,
    },
    {
      'name': 'Hamza Ali',
      'country': 'Pakistan',
      'category': 'Gaming',
      'followers': '5.4K',
      'level': '12',
      'online': true,
      'isHot': false,
    },
    {
      'name': 'Zara Khan',
      'country': 'Saudi Arabia',
      'category': 'Music',
      'followers': '9.7K',
      'level': '22',
      'online': false,
      'isHot': false,
    },
  ];

  // Approved category order: Do not change.
  final List<String> categories = [
    'All',
    'Popular',
    'HOT 🔥',
    'Music',
    'Gaming',
    'Online',
  ];

  List<Map<String, dynamic>> get filteredUsers {
    final query = searchController.text.toLowerCase();

    return users.where((user) {
      final matchesSearch =
          user['name'].toString().toLowerCase().contains(query) ||
          user['country'].toString().toLowerCase().contains(query);

      final matchesCategory =
          selectedCategory == 'All' ||
          user['category'] == selectedCategory ||
          (selectedCategory == 'HOT 🔥' &&
              user['isHot'] == true) ||
          (selectedCategory == 'Online' &&
              user['online'] == true);

      return matchesSearch && matchesCategory;
    }).toList();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore HUM LIVE'),
        actions: [
          IconButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Explore notifications coming soon'),
                ),
              );
            },
            icon: const Icon(Icons.notifications),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search users and countries...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Discover People',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = categories[index];
                final selected = selectedCategory == category;

                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  selectedColor: humPink,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black,
                  ),
                  onSelected: (_) {
                    setState(() {
                      selectedCategory = category;
                    });
                  },
                );
              },
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Suggested Users',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          if (filteredUsers.isEmpty)
            const Padding(
              padding: EdgeInsets.all(25),
              child: Center(
                child: Text('No users found'),
              ),
            ),

          ...filteredUsers.map((user) {
            return Card(
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                contentPadding: const EdgeInsets.all(10),
                leading: Stack(
                  children: [
                    const CircleAvatar(
                      radius: 27,
                      backgroundColor: humPink,
                      child: Icon(
                        Icons.person,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    if (user['online'] == true)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: Colors.green,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        user['name'],
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (user['isHot'] == true) ...[
                      const SizedBox(width: 6),
                      const Text(
                        '🔥 HOT',
                        style: TextStyle(
                          color: Colors.deepOrange,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  '${user['country']} • ${user['followers']} followers • Level ${user['level']}',
                ),
                trailing: ElevatedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Follow ${user['name']} demo action',
                        ),
                      ),
                    );
                  },
                  child: const Text('Follow'),
                ),
              ),
            );
          }),

          const SizedBox(height: 20),

          const Text(
            'Discover Live Rooms',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          Card(
            child: ListTile(
              leading: const Icon(
                Icons.live_tv,
                color: humPink,
                size: 32,
              ),
              title: const Text('Popular Live Rooms'),
              subtitle: const Text(
                'Explore live streaming rooms',
              ),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Live room discovery coming soon'),
                  ),
                );
              },
            ),
          ),

          Card(
            child: ListTile(
              leading: const Icon(
                Icons.emoji_events,
                color: humGold,
                size: 32,
              ),
              title: const Text('Top Rankings'),
              subtitle: const Text(
                'Discover top users and streamers',
              ),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Rankings coming soon'),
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
