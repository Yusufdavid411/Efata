import 'package:flutter/material.dart';

class PassengerHelpScreen extends StatelessWidget {
  const PassengerHelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                const ExpansionTile(
                  title: Text('How do I book a delivery?'),
                  children: [
                    ListTile(
                      title: Text(
                        'Open Send Goods, select the pickup and drop-off points, then choose a vehicle and review your order.',
                      ),
                    ),
                  ],
                ),
                const ExpansionTile(
                  title: Text('Where is my delivery?'),
                  children: [
                    ListTile(
                      title: Text(
                        'Open your active order to see its progress and the driver location when available.',
                      ),
                    ),
                  ],
                ),
                ListTile(
                  leading: const Icon(Icons.support_agent_outlined),
                  title: const Text('Get help with an order'),
                  subtitle: const Text('Open the delivery and use its chat.'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pushNamed(context, '/orders'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PassengerSafetyScreen extends StatelessWidget {
  const PassengerSafetyScreen({super.key, required this.emailVerified});

  final bool emailVerified;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trust & Safety')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    emailVerified
                        ? Icons.mark_email_read_outlined
                        : Icons.email_outlined,
                  ),
                  title: Text(
                    emailVerified ? 'Email verified' : 'Email not verified',
                  ),
                  subtitle: const Text(
                    'Email confirmation verifies access to your inbox.',
                  ),
                ),
                const ListTile(
                  leading: Icon(Icons.lock_outline),
                  title: Text('Protect your account'),
                  subtitle: Text(
                    'Keep your password and verification codes private.',
                  ),
                ),
                const ListTile(
                  leading: Icon(Icons.chat_bubble_outline),
                  title: Text('Keep delivery conversations in the app'),
                  subtitle: Text(
                    'Use your order chat for pickup and drop-off details.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
