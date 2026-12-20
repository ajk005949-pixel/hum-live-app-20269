import 'package:flutter/material.dart';

import '../main.dart';
import '../services/hum_live_premium_appeals_api.dart';

class PremiumAppealSubmissionPage extends StatefulWidget {
  final String roomId;

  const PremiumAppealSubmissionPage({super.key, required this.roomId});

  @override
  State<PremiumAppealSubmissionPage> createState() =>
      _PremiumAppealSubmissionPageState();
}

class _PremiumAppealSubmissionPageState
    extends State<PremiumAppealSubmissionPage> {
  final HumLivePremiumAppealsApi _api = HumLivePremiumAppealsApi();
  final TextEditingController _description = TextEditingController();
  String _category = 'connection_lost';
  bool _submitting = false;

  Future<void> _submit() async {
    if (_submitting) return;
    final description = _description.text.trim();
    if (description.length < 10 || description.length > 1000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Describe the issue in 10 to 1000 characters.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await _api.submit(
        roomId: widget.roomId,
        category: _category,
        description: description,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Technical report submitted for review. No automatic refund is made.'),
        ),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _description.dispose();
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Premium Technical Report'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'Report a technical issue',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Use this form only if the Premium session ended early because of a genuine technical problem. Your report is evidence for review, not automatic proof of a platform failure or an automatic refund.',
          ),
          const SizedBox(height: 18),
          DropdownButtonFormField<String>(
            value: _category,
            decoration: const InputDecoration(
              labelText: 'Issue category',
              border: OutlineInputBorder(),
              filled: true,
              fillColor: Colors.white,
            ),
            items: const [
              DropdownMenuItem(value: 'connection_lost', child: Text('Connection lost')),
              DropdownMenuItem(value: 'app_crash', child: Text('App crash')),
              DropdownMenuItem(value: 'server_error', child: Text('Server error')),
              DropdownMenuItem(value: 'power_or_network', child: Text('Power or network issue')),
              DropdownMenuItem(value: 'other', child: Text('Other technical issue')),
            ],
            onChanged: _submitting ? null : (value) {
              if (value != null) setState(() => _category = value);
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _description,
            minLines: 5,
            maxLines: 8,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'What happened?',
              hintText: 'Describe the issue and what you observed.',
              border: OutlineInputBorder(),
              filled: true,
              fillColor: Colors.white,
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit for review'),
            ),
          ),
        ],
      ),
    );
  }
}
