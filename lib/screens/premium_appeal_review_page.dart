import 'package:flutter/material.dart';

import '../main.dart';
import '../services/hum_live_premium_appeals_api.dart';

class PremiumAppealReviewPage extends StatefulWidget {
  const PremiumAppealReviewPage({super.key});

  @override
  State<PremiumAppealReviewPage> createState() => _PremiumAppealReviewPageState();
}

class _PremiumAppealReviewPageState extends State<PremiumAppealReviewPage> {
  final HumLivePremiumAppealsApi _api = HumLivePremiumAppealsApi();
  late Future<List<PremiumSessionAppeal>> _appeals;
  final Set<String> _busyAppeals = {};

  @override
  void initState() {
    super.initState();
    _appeals = _api.fetchPendingAppeals();
  }

  void _refresh() {
    setState(() => _appeals = _api.fetchPendingAppeals());
  }

  Future<void> _review(PremiumSessionAppeal appeal, String decision) async {
    final noteController = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(decision == 'uphold_penalty'
            ? 'Uphold Premium penalty'
            : 'Approve financial review'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Write the reason for this decision. This note is saved in the audit record.'),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              minLines: 3,
              maxLines: 5,
              maxLength: 1000,
              decoration: const InputDecoration(
                hintText: 'Review reason (at least 5 characters)',
                border: OutlineInputBorder(),
              ),
            ),
            if (decision == 'approve_financial_review') ...[
              const SizedBox(height: 8),
              const Text(
                'This flags the case for separate financial reconciliation. It does not automatically refund or change balances.',
                style: TextStyle(fontSize: 12, color: Colors.deepOrange),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = noteController.text.trim();
              if (value.length >= 5) Navigator.pop(dialogContext, value);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    noteController.dispose();
    if (note == null || !mounted) return;

    setState(() => _busyAppeals.add(appeal.appealId));
    try {
      await _api.decide(
        appealId: appeal.appealId,
        decision: decision,
        note: note,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Review decision saved with audit record.')),
      );
      _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busyAppeals.remove(appeal.appealId));
    }
  }

  String _categoryLabel(String value) => switch (value) {
        'connection_lost' => 'Connection lost',
        'app_crash' => 'App crash',
        'server_error' => 'Server error',
        'power_or_network' => 'Power or network issue',
        _ => 'Other technical issue',
      };

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: humLightPink,
      appBar: AppBar(
        title: const Text('Premium Appeal Review'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh appeals',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<PremiumSessionAppeal>>(
        future: _appeals,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: humPink));
          }
          if (snapshot.hasError) {
            return _message(
              'Could not load pending appeals.',
              snapshot.error.toString().replaceFirst('Exception: ', ''),
              retry: _refresh,
            );
          }
          final appeals = snapshot.data ?? const <PremiumSessionAppeal>[];
          if (appeals.isEmpty) {
            return _message(
              'No pending appeals',
              'New host technical reports will appear here for review.',
              retry: _refresh,
            );
          }
          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: appeals.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final appeal = appeals[index];
                final busy = _busyAppeals.contains(appeal.appealId);
                return Card(
                  color: Colors.white,
                  elevation: 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.report_problem, color: humPink),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _categoryLabel(appeal.category),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const Chip(label: Text('PENDING')),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('Room: ${appeal.roomId}'),
                        Text('Host UID: ${appeal.hostUid}'),
                        if (appeal.createdAt != null)
                          Text('Submitted: ${appeal.createdAt!.toLocal()}'),
                        const SizedBox(height: 10),
                        const Text('Host report',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(appeal.description),
                        const SizedBox(height: 8),
                        const Text(
                          'Unverified report: this statement alone does not establish a platform failure.',
                          style: TextStyle(
                            color: Colors.deepOrange,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (busy)
                          const Center(child: CircularProgressIndicator(color: humPink))
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed: () => _review(appeal, 'uphold_penalty'),
                                child: const Text('Uphold penalty'),
                              ),
                              FilledButton(
                                onPressed: () => _review(
                                  appeal,
                                  'approve_financial_review',
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: humPink,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('Approve financial review'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _message(String title, String detail, {required VoidCallback retry}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.fact_check_outlined, size: 48, color: humPink),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 8),
            Text(detail, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }
}
