

import 'package:flutter/material.dart';
import '../main.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool notifications = true;
  bool privateAccount = false;
  bool darkMode = false;
  bool lowInternet = false;

  String language = 'اردو';
  String country = 'Pakistan';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'اکاؤنٹ کی ترتیبات',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          SwitchListTile(
            title: const Text('Notifications'),
            subtitle: const Text('اطلاعات وصول کریں'),
            value: notifications,
            activeColor: humPink,
            onChanged: (value) {
              setState(() => notifications = value);
            },
          ),

          SwitchListTile(
            title: const Text('Private Account'),
            subtitle: const Text('اپنا اکاؤنٹ نجی رکھیں'),
            value: privateAccount,
            activeColor: humPink,
            onChanged: (value) {
              setState(() => privateAccount = value);
            },
          ),

          SwitchListTile(
            title: const Text('Dark Mode'),
            subtitle: const Text('ڈارک تھیم'),
            value: darkMode,
            activeColor: humPink,
            onChanged: (value) {
              setState(() => darkMode = value);
            },
          ),

          SwitchListTile(
            title: const Text('Low Internet Mode'),
            subtitle: const Text('کم انٹرنیٹ استعمال کریں'),
            value: lowInternet,
            activeColor: humPink,
            onChanged: (value) {
              setState(() => lowInternet = value);
            },
          ),

          const Divider(),

          ListTile(
            leading: const Icon(Icons.language, color: humPink),
            title: const Text('Language'),
            subtitle: Text(language),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () async {
              final result = await showDialog<String>(
                context: context,
                builder: (context) => SimpleDialog(
                  title: const Text('Select Language'),
                  children: [
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'اردو'),
                      child: const Text('اردو'),
                    ),
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'English'),
                      child: const Text('English'),
                    ),
                  ],
                ),
              );

              if (result != null) {
                setState(() => language = result);
              }
            },
          ),

          ListTile(
            leading: const Icon(Icons.public, color: humPink),
            title: const Text('Country'),
            subtitle: Text(country),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () async {
              final result = await showDialog<String>(
                context: context,
                builder: (context) => SimpleDialog(
                  title: const Text('Select Country'),
                  children: [
                    for (final item in [
                      'Pakistan',
                      'India',
                      'UAE',
                      'Saudi Arabia',
                      'United Kingdom',
                      'United States',
                      'Bangladesh',
                      'Afghanistan',
                      'Turkey',
                      'Canada',
                    ])
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, item),
                        child: Text(item),
                      ),
                  ],
                ),
              );

              if (result != null) {
                setState(() => country = result);
              }
            },
          ),

          const Divider(),

          ListTile(
            leading: const Icon(Icons.lock_outline, color: humPink),
            title: const Text('Privacy & Security'),
            subtitle: const Text('اکاؤنٹ کی حفاظت اور پرائیویسی'),
            onTap: () {
              _showMessage(context, 'Security settings coming soon');
            },
          ),

          ListTile(
            leading: const Icon(Icons.block, color: humPink),
            title: const Text('Blocked Users'),
            subtitle: const Text('بلاک کیے گئے صارفین'),
            onTap: () {
              _showMessage(context, 'Blocked users list coming soon');
            },
          ),

          ListTile(
            leading: const Icon(Icons.help_outline, color: humPink),
            title: const Text('Help & Support'),
            subtitle: const Text('مدد اور رابطہ'),
            onTap: () {
              _showMessage(context, 'HUM LIVE Support coming soon');
            },
          ),

          ListTile(
            leading: const Icon(Icons.info_outline, color: humPink),
            title: const Text('About HUM LIVE'),
            subtitle: const Text('App version 1.0.0'),
            onTap: () {
              _showMessage(context, 'Welcome to HUM LIVE');
            },
          ),

          const SizedBox(height: 20),

          const Center(
            child: Text(
              'HUM LIVE',
              style: TextStyle(
                color: humPink,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          const Center(
            child: Text(
              'Your Live Streaming Community',
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
