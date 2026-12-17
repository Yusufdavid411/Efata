import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Public sign-in help: opening a draft never sends a message automatically.
class LoginSupportScreen extends StatelessWidget {
  const LoginSupportScreen({super.key, this.email = ''});
  final String email;
  static const supportEmail = String.fromEnvironment(
    'EFATA_SUPPORT_EMAIL',
    defaultValue: 'hello@efata.ng',
  );

  Future<void> _contact(BuildContext context) async {
    final uri = Uri(
      scheme: 'mailto',
      path: supportEmail,
      query:
          'subject=${Uri.encodeComponent('EFATA sign-in help')}&body=${Uri.encodeComponent('Hello EFATA team,\n\nI need help signing in.\nAccount email: $email\nAccount type: \nError shown: \n\nPlease help me regain access.\n')}',
    );
    var opened = false;
    try {
      opened = await launchUrl(uri);
    } catch (_) {
      // The address remains available to copy if no mail app is configured.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No email app opened. Copy the support address below and email us.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sign-in help')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Text(
            'Let’s get you back in',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text('You can get help here without signing in.'),
          const SizedBox(height: 24),
          const ExpansionTile(
            title: Text('My driver application was rejected'),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(
                  'You can sign in to review the feedback and update your verification documents. Open Profile, then Driver verification. You can receive jobs once Efata approves your application.',
                ),
              ),
            ],
          ),
          const ExpansionTile(
            title: Text('My account is unavailable or suspended'),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(
                  'Contact Efata with your account email and the message you see. Staff will review the account status. Don’t create another account to bypass a suspension.',
                ),
              ),
            ],
          ),
          const ExpansionTile(
            title: Text('Email confirmation or sign-in problems'),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(
                  'Check your inbox and Spam for the confirmation email. If sign-in was interrupted, check your connection and try again. For Google sign-in, choose the same Google account you registered with.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _contact(context),
            icon: const Icon(Icons.mail_outline),
            label: const Text('Email Efata support'),
          ),
          const SizedBox(height: 12),
          Center(child: SelectableText(supportEmail)),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(const ClipboardData(text: supportEmail));
              if (context.mounted)
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Support address copied.')),
                );
            },
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copy support email'),
          ),
          const SizedBox(height: 12),
          const Text(
            'Your email app opens a draft for you to review and send. Include your account email, the error and, if helpful, a screenshot. Never send your password, sign-in code or bank PIN.',
          ),
        ],
      ),
    ),
  );
}
