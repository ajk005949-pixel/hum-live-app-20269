

          ListTile(
            leading: const Icon(
              Icons.history,
              color: humPink,
            ),
            title: const Text('Transaction History'),
            subtitle: const Text('Recharge and payment records'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Transaction history coming soon'),
                ),
              );
            },
          ),

          ListTile(
            leading: const Icon(
              Icons.account_balance_wallet,
              color: humPink,
            ),
            title: const Text('My Earnings'),
            subtitle: const Text('View your demo earnings'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Earnings page coming soon'),
                ),
              );
            },
          ),

          ListTile(
            leading: const Icon(
              Icons.money,
              color: humPink,
            ),
            title: const Text('Withdraw Money'),
            subtitle: const Text('Withdrawal service coming soon'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Withdrawal service coming soon'),
                ),
              );
            },
          ),

          const SizedBox(height: 20),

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
        ],
      ),
    );
  }

  Widget _paymentTile({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: Icon(icon, color: humPink, size: 28),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 16,
        ),
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$title payment is not connected yet'),
            ),
          );
        },
      ),
    );
  }
}
