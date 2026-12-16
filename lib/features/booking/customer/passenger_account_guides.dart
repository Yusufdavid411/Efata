import 'package:flutter/material.dart';

import '../../../core/services/efata_api_client.dart';
import 'passenger_support_chat.dart';
import 'passenger_support_requests.dart';

class PassengerHelpScreen extends StatelessWidget {
  const PassengerHelpScreen({super.key, this.apiClient});

  final EfataApiClient? apiClient;

  @override
  Widget build(BuildContext context) {
    final api = apiClient ?? EfataApiClient.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.support_agent_outlined),
                title: const Text('Chat with Efata Support'),
                subtitle: const Text('Get automated help anytime.'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PassengerSupportChat(apiClient: api),
                  ),
                ),
              ),
            ),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.report_gmailerrorred_outlined),
                    title: const Text('Report a delivery issue'),
                    subtitle: const Text(
                      'Choose a delivery and tell us what happened.',
                    ),
                    onTap: () => openSupportRequestForm(
                      context,
                      api: api,
                      delivery: true,
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: const Text('My support requests'),
                    subtitle: const Text('Check updates and reply to staff.'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PassengerSupportRequests(api: api),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: const Text('Talk to Efata staff'),
                    subtitle: const Text('Send a message to the support team.'),
                    onTap: () => openSupportRequestForm(context, api: api),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Browse help topics',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  for (final topic in passengerSupportTopics)
                    ExpansionTile(
                      title: Text(topic.title),
                      leading: Icon(topic.icon),
                      children: [
                        for (final answer in topic.answers)
                          ListTile(
                            title: Text(answer.question),
                            subtitle: Text(answer.response),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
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
