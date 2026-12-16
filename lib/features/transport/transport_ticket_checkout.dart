import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Test-mode checkout for a held departure. The server, not the browser or the
/// Flutter price estimate, determines what was paid and issues the ticket.
class TransportTicketCheckout extends StatefulWidget {
  const TransportTicketCheckout({
    super.key,
    required this.prepare,
    required this.verify,
    this.canPrepare = true,
    this.openCheckout = _openCheckout,
    this.onStatusChanged,
  });

  final Future<Map<String, dynamic>> Function() prepare;
  final Future<Map<String, dynamic>> Function(String reference) verify;
  final bool canPrepare;
  final Future<bool> Function(Uri url) openCheckout;
  final ValueChanged<String>? onStatusChanged;

  static Future<bool> _openCheckout(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  @override
  State<TransportTicketCheckout> createState() =>
      _TransportTicketCheckoutState();
}

class _TransportTicketCheckoutState extends State<TransportTicketCheckout> {
  Map<String, dynamic>? _receipt;
  Uri? _checkoutUrl;
  String? _message;
  bool _busy = false;

  Map<String, dynamic> _parse(Map<String, dynamic> response) {
    final nested = response['result'];
    final data = nested is Map ? Map<String, dynamic>.from(nested) : response;
    final reference = data['reference'];
    final status = data['status'];
    if (reference is! String ||
        !RegExp(r'^efata-[0-9a-f]{32}$').hasMatch(reference) ||
        !const {'pending', 'confirmed', 'reconciliation'}.contains(status)) {
      throw const FormatException('Invalid checkout response');
    }
    return data;
  }

  Future<void> _run(Future<void> Function() work, String failure) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await work();
    } catch (_) {
      if (mounted) setState(() => _message = failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save(Map<String, dynamic> data, {Uri? checkoutUrl}) {
    if (!mounted) return;
    final status = data['status'] as String;
    setState(() {
      _receipt = data;
      if (checkoutUrl != null) _checkoutUrl = checkoutUrl;
      if (status == 'pending' && checkoutUrl == null) {
        _message = 'Payment is not confirmed yet. You can check again.';
      }
    });
    widget.onStatusChanged?.call(status);
  }

  Future<void> _prepare() => _run(
    () async {
      final data = _parse(await widget.prepare());
      Uri? link;
      if (data['status'] == 'pending') {
        final raw = data['checkoutUrl'];
        link = raw is String ? Uri.tryParse(raw) : null;
        if (link == null ||
            link.scheme != 'https' ||
            link.host != 'checkout.paystack.com' ||
            link.userInfo.isNotEmpty ||
            link.hasPort) {
          throw const FormatException('Invalid checkout link');
        }
      }
      _save(data, checkoutUrl: link);
    },
    'Couldn’t prepare test checkout. Check your connection or refresh departure availability.',
  );

  Future<void> _open() => _run(() async {
    if (!await widget.openCheckout(_checkoutUrl!)) {
      throw StateError('A browser could not open the checkout');
    }
  }, 'Couldn’t open Paystack. You can try again.');

  Future<void> _verify() => _run(
    () async {
      final ref = _receipt!['reference'] as String;
      final data = _parse(await widget.verify(ref));
      if (data['reference'] != ref) {
        throw const FormatException('Mismatched checkout reference');
      }
      _save(data);
    },
    'Couldn’t verify payment right now. Check again before trying another payment.',
  );

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    final status = receipt?['status'];
    final kobo = int.tryParse(receipt?['totalKobo']?.toString() ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Test checkout only. No real money will be taken.'),
        if (receipt == null) ...[
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy || !widget.canPrepare ? null : _prepare,
            child: Text(_busy ? 'Preparing…' : 'Prepare test checkout'),
          ),
        ] else ...[
          const SizedBox(height: 8),
          if (kobo != null)
            Text('Test total: ₦${(kobo / 100).toStringAsFixed(2)}'),
          Text('Seats: ${receipt['seats']}'),
          SelectableText('Reference: ${receipt['reference']}'),
          if (status == 'confirmed')
            const Text('Test ticket confirmed.')
          else if (status == 'reconciliation')
            const Text(
              'Payment was verified, but the seats weren’t confirmed. Keep the reference for review.',
            )
          else ...[
            FilledButton(
              onPressed: _busy || _checkoutUrl == null ? null : _open,
              child: const Text('Open Paystack test checkout'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : _verify,
              child: const Text('Check payment status'),
            ),
          ],
        ],
        if (_message case final message?) Text(message),
      ],
    );
  }
}
