import 'package:flutter/material.dart';

import '../../../core/services/efata_api_client.dart';
import 'passenger_support_requests.dart';

typedef SupportAnswer = ({
  String question,
  String response,
  List<String> terms,
});
typedef SupportTopic = ({
  String title,
  IconData icon,
  List<SupportAnswer> answers,
});

const passengerSupportTopics = <SupportTopic>[
  (
    title: 'Tracking and delivery',
    icon: Icons.local_shipping_outlined,
    answers: [
      (
        question: 'Where is my delivery?',
        response:
            'Open Orders and select your active delivery to see its status and the driver’s location when available. If a driver has accepted, use the delivery chat to ask for an update.',
        terms: [
          'track',
          'tracking',
          'location',
          'where',
          'late',
          'delay',
          'delayed',
          'driver',
        ],
      ),
      (
        question: 'My parcel is missing or damaged',
        response:
            'Check the delivery status and confirm whether the recipient received it. Keep the order reference and any photos of the parcel and packaging. If the delivery is still active, contact the driver through its chat. This assistant cannot open a claim.',
        terms: [
          'missing',
          'damaged',
          'damage',
          'lost',
          'not delivered',
          'wrong address',
          'wrong place',
        ],
      ),
    ],
  ),
  (
    title: 'Booking and cancellations',
    icon: Icons.event_available_outlined,
    answers: [
      (
        question: 'How do I book a delivery?',
        response:
            'Open Send Goods, choose pickup and drop-off, select a vehicle, and review the delivery details before submitting. Use Schedule if you need a later pickup.',
        terms: [
          'book',
          'booking',
          'schedule',
          'reschedule',
          'vehicle',
          'send goods',
        ],
      ),
      (
        question: 'How do I cancel a delivery?',
        response:
            'Open your pending delivery and choose Cancel Delivery. Once a driver accepts, the app no longer offers that cancellation button. Use the delivery chat to discuss pickup changes with your driver.',
        terms: [
          'cancel',
          'cancellation',
          'cancel my booking',
          'cancel booking',
          'change pickup',
          'change drop off',
        ],
      ),
    ],
  ),
  (
    title: 'Payments',
    icon: Icons.payments_outlined,
    answers: [
      (
        question: 'I have a payment issue',
        response:
            'Open the delivery and check its payment method and status. For a transfer that has already left your bank, keep the transaction reference and receipt while checking the status. This assistant cannot verify a bank transfer or issue a refund.',
        terms: [
          'payment',
          'transfer',
          'cash',
          'refund',
          'charged',
          'charge',
          'bank',
          'paid',
        ],
      ),
    ],
  ),
  (
    title: 'Account and safety',
    icon: Icons.shield_outlined,
    answers: [
      (
        question: 'I need help with my account',
        response:
            'Open Profile Info to review your contact details. If you are changing your email, follow the confirmation instructions sent to your inboxes. Check Spam if you cannot find a confirmation email.',
        terms: [
          'account',
          'profile',
          'email',
          'verification',
          'verify',
          'sign in',
          'login',
        ],
      ),
      (
        question: 'I have a safety concern',
        response:
            'For immediate danger, contact local emergency services. For delivery coordination, keep messages in the delivery chat. Keep your order reference if the issue needs to be reviewed.',
        terms: [
          'safety',
          'unsafe',
          'threat',
          'threatened',
          'danger',
          'harassment',
          'emergency',
        ],
      ),
    ],
  ),
];

String passengerSupportReply(String message) {
  final normalized = message.toLowerCase().replaceAll(
    RegExp(r'[^a-z0-9 ]'),
    ' ',
  );
  final text = ' ${normalized.replaceAll(RegExp(r'\s+'), ' ').trim()} ';
  SupportAnswer? best;
  var bestScore = 0;
  for (final topic in passengerSupportTopics) {
    for (final answer in topic.answers) {
      if (message.trim().toLowerCase() == answer.question.toLowerCase()) {
        return answer.response;
      }
      final score = answer.terms
          .where((term) => text.contains(' $term '))
          .fold(0, (score, term) => score + (term.contains(' ') ? 2 : 1));
      if (score > 0 && score >= bestScore) {
        best = answer;
        bestScore = score;
      }
    }
  }
  return best?.response ??
      'Could you tell me what went wrong? For example, is the delivery late, is the parcel missing, or is there a payment or account issue?';
}

class PassengerSupportChat extends StatefulWidget {
  const PassengerSupportChat({super.key, this.apiClient});

  final EfataApiClient? apiClient;

  @override
  State<PassengerSupportChat> createState() => _PassengerSupportChatState();
}

class _PassengerSupportChatState extends State<PassengerSupportChat> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <({String text, bool passenger})>[
    (
      text:
          'Hi, I’m Efata’s automated support assistant. What can I help you with?',
      passenger: false,
    ),
  ];

  void _send(String text) {
    final message = text.trim();
    if (message.isEmpty) return;
    _input.clear();
    setState(() {
      _messages.add((text: message, passenger: true));
      _messages.add((text: passengerSupportReply(message), passenger: false));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Efata Support'),
        actions: [
          IconButton(
            tooltip: 'Talk to Efata staff',
            onPressed: () => openSupportRequestForm(
              context,
              api: widget.apiClient ?? EfataApiClient.instance,
            ),
            icon: const Icon(Icons.person_outline),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                children: [
                  for (final message in _messages)
                    Align(
                      alignment: message.passenger
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 420),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: message.passenger
                              ? colors.primaryContainer
                              : colors.surfaceContainerHigh,
                        ),
                        child: Text(
                          message.text,
                          style: TextStyle(
                            color: message.passenger
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                  if (_messages.length == 1)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final topic in passengerSupportTopics)
                          ActionChip(
                            label: Text(topic.answers.first.question),
                            onPressed: () =>
                                _send(topic.answers.first.question),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      maxLength: 500,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: const InputDecoration(
                        labelText: 'Describe your issue',
                        counterText: '',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Send message',
                    icon: const Icon(Icons.send_rounded),
                    onPressed: () => _send(_input.text),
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
