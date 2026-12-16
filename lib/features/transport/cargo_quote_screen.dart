import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/services/efata_api_client.dart';

String _newRequestKey() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class CargoQuoteScreen extends StatefulWidget {
  const CargoQuoteScreen({
    super.key,
    required this.parkId,
    required this.park,
    this.send,
  });
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>)? send;
  final String parkId;
  final String park;

  @override
  State<CargoQuoteScreen> createState() => _CargoQuoteScreenState();
}

class _CargoQuoteScreenState extends State<CargoQuoteScreen> {
  final _form = GlobalKey<FormState>();
  final _requestKey = _newRequestKey();
  final _fields = <String, String>{};
  Map<String, dynamic>? _pending;
  bool _sending = false;
  bool _failed = false;

  Future<void> _send() async {
    if (_sending) return;
    final form = _form.currentState;
    if (_pending == null) {
      if (form == null || !form.validate()) return;
      form.save();
      _pending = {
        'parkId': widget.parkId,
        'requestKey': _requestKey,
        ..._fields,
        'weightKg': double.parse(_fields['weightKg']!),
      };
    }
    setState(() {
      _sending = true;
      _failed = false;
    });
    try {
      await (widget.send ?? EfataApiClient.instance.requestCargoQuote)(
        _pending!,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _field(String key, String label, int limit, {bool optional = false}) =>
      TextFormField(
        decoration: InputDecoration(labelText: label),
        readOnly: _pending != null,
        maxLength: limit,
        keyboardType: key == 'weightKg'
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        validator: (value) {
          final text = value?.trim() ?? '';
          if (!optional && text.isEmpty) return 'Enter $label';
          if (key == 'weightKg' &&
              (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text) ||
                  (double.tryParse(text) ?? 0) <= 0 ||
                  (double.tryParse(text) ?? 0) > 100000)) {
            return 'Enter up to 100,000 kg with no more than two decimals';
          }
          return null;
        },
        onSaved: (value) => _fields[key] = value?.trim() ?? '',
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Request a cargo quote')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(widget.park, style: Theme.of(context).textTheme.titleLarge),
          const Text(
            'The company will reply with a price. No payment is taken.',
          ),
          _field('pickup', 'Pickup location', 300),
          _field('destination', 'Destination', 300),
          _field('cargoType', 'Cargo type', 100),
          _field('dimensions', 'Dimensions (L × W × H with units)', 100),
          _field('weightKg', 'Weight (kg)', 9),
          _field(
            'pickupDetails',
            'Pickup requirements (optional)',
            500,
            optional: true,
          ),
          if (_failed)
            const Text(
              'Could not verify delivery of the request. Retry to avoid a duplicate.',
            ),
          FilledButton(
            onPressed: _sending ? null : _send,
            child: Text(
              _sending
                  ? 'Sending…'
                  : _failed
                  ? 'Retry request'
                  : 'Send quote request',
            ),
          ),
        ],
      ),
    ),
  );
}

class CargoQuoteHistoryScreen extends StatefulWidget {
  const CargoQuoteHistoryScreen({super.key});

  @override
  State<CargoQuoteHistoryScreen> createState() =>
      _CargoQuoteHistoryScreenState();
}

class _CargoQuoteHistoryScreenState extends State<CargoQuoteHistoryScreen> {
  late Future<Map<String, dynamic>> _quotes = EfataApiClient.instance
      .readCargoQuotes();

  Future<void> _refresh() async {
    setState(() => _quotes = EfataApiClient.instance.readCargoQuotes());
    try {
      await _quotes;
    } catch (_) {
      // The error is displayed below and the user can retry.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My cargo quotes')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _quotes,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: _refresh,
              child: const Text('Try again'),
            ),
          );
        }
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final quotes = (snapshot.data?['quotes'] as List? ?? const [])
            .whereType<Map<String, dynamic>>();
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (quotes.isEmpty)
                const ListTile(title: Text('No cargo quotes yet')),
              for (final q in quotes)
                ListTile(
                  title: Text('${q['pickup']} → ${q['destination']}'),
                  subtitle: Text(
                    q['amountKobo'] == null
                        ? 'Awaiting a quote'
                        : '₦${((num.tryParse('${q['amountKobo']}') ?? 0) / 100).toStringAsFixed(2)} · ${q['response'] ?? ''}',
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
