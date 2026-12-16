import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/models/efata_api_models.dart';
import '../../../core/services/efata_api_client.dart';

const _topics = {
  'delivery': 'Delivery issue',
  'payment': 'Payment',
  'account': 'Account',
  'other': 'Something else',
};

String newSupportRequestId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String supportStatus(Object? status) => switch (status) {
  'resolved' => 'Resolved',
  'waiting_for_passenger' => 'Awaiting your reply',
  _ => 'Open',
};

List<Map<String, dynamic>> _records(Object? value) =>
    value is List ? value.whereType<Map<String, dynamic>>().toList() : [];

void _notice(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> openSupportRequestForm(
  BuildContext context, {
  required EfataApiClient api,
  bool delivery = false,
}) async {
  final id = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => _SupportRequestForm(api: api, delivery: delivery),
    ),
  );
  if (!context.mounted || id == null) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SupportThread(api: api, id: id),
    ),
  );
}

class _SupportRequestForm extends StatefulWidget {
  const _SupportRequestForm({required this.api, required this.delivery});

  final EfataApiClient api;
  final bool delivery;

  @override
  State<_SupportRequestForm> createState() => _SupportRequestFormState();
}

class _SupportRequestFormState extends State<_SupportRequestForm> {
  final _subject = TextEditingController();
  final _description = TextEditingController();
  final _form = GlobalKey<FormState>();
  final _photos = <Uint8List>[];
  final _id = newSupportRequestId();
  late String _topic = widget.delivery ? 'delivery' : 'other';
  late Future<List<EfataOrder>> _orders = _loadOrders();
  String? _orderId;
  bool _saving = false;
  bool _addingPhoto = false;

  Future<List<EfataOrder>> _loadOrders() =>
      widget.api.listAllOrders().timeout(const Duration(seconds: 15));

  Future<void> _addPhoto() async {
    if (_addingPhoto || _photos.length >= 3) return;
    setState(() => _addingPhoto = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 65,
      );
      final bytes = await picked?.readAsBytes();
      if (!mounted || bytes == null) return;
      final jpeg =
          bytes.length >= 3 &&
          bytes[0] == 255 &&
          bytes[1] == 216 &&
          bytes[2] == 255;
      final png =
          bytes.length >= 8 &&
          const [
            137,
            80,
            78,
            71,
            13,
            10,
            26,
            10,
          ].asMap().entries.every((entry) => bytes[entry.key] == entry.value);
      if (bytes.length > 256 * 1024 || (!jpeg && !png)) {
        _notice(context, 'Choose a smaller JPEG or PNG photo.');
        return;
      }
      setState(() => _photos.add(bytes));
    } catch (_) {
      if (mounted) _notice(context, 'Could not open the photo. Try again.');
    } finally {
      if (mounted) setState(() => _addingPhoto = false);
    }
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (_topic == 'delivery' && _orderId == null) {
      _notice(context, 'Select the delivery you need help with.');
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await widget.api.writeSupport({
        'action': 'create',
        'id': _id,
        'topic': _topic,
        'subject': _subject.text.trim(),
        'body': _description.text.trim(),
        if (_topic == 'delivery') 'orderId': _orderId,
        'photos': _photos.map(base64Encode).toList(),
      });
      if (mounted) Navigator.of(context).pop(id);
    } catch (_) {
      if (!mounted) return;
      _notice(context, 'Could not send your request. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _subject.dispose();
    _description.dispose();
    super.dispose();
  }

  String? _required(String? text) =>
      text?.trim().isNotEmpty == true ? null : 'Required';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.delivery ? 'Report a delivery issue' : 'Talk to Efata staff',
      ),
    ),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Send a request to Efata staff. Replies will appear in My support requests.',
            ),
            const SizedBox(height: 16),
            if (!widget.delivery)
              DropdownButtonFormField<String>(
                initialValue: _topic,
                decoration: const InputDecoration(labelText: 'Topic'),
                items: [
                  for (final topic in _topics.entries)
                    DropdownMenuItem(
                      value: topic.key,
                      child: Text(topic.value),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _topic = value!),
              ),
            if (_topic == 'delivery') ...[
              const SizedBox(height: 12),
              FutureBuilder<List<EfataOrder>>(
                future: _orders,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: () => setState(() => _orders = _loadOrders()),
                      child: const Text('Could not load deliveries. Try again'),
                    );
                  }
                  final orders = snapshot.data
                      ?.where((order) => order.id.isNotEmpty)
                      .toList();
                  if (orders == null) return const LinearProgressIndicator();
                  if (orders.isEmpty) {
                    return const Text('You have no deliveries to report.');
                  }
                  return DropdownButtonFormField<String>(
                    initialValue: _orderId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Delivery'),
                    items: [
                      for (final order in orders)
                        DropdownMenuItem(
                          value: order.id,
                          child: Text(
                            '${order.pickup} → ${order.dropoff} · ${order.id.split('-').first}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _orderId = value),
                  );
                },
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _subject,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'Subject'),
              maxLength: 120,
              validator: _required,
            ),
            TextFormField(
              controller: _description,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'What happened?'),
              minLines: 3,
              maxLines: 7,
              maxLength: 2000,
              validator: _required,
            ),
            if (_photos.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  for (var index = 0; index < _photos.length; index++)
                    InputChip(
                      avatar: Image.memory(_photos[index], fit: BoxFit.cover),
                      label: Text('Photo ${index + 1}'),
                      onDeleted: _saving
                          ? null
                          : () => setState(() => _photos.removeAt(index)),
                    ),
                ],
              ),
            OutlinedButton.icon(
              onPressed: _saving || _addingPhoto || _photos.length >= 3
                  ? null
                  : _addPhoto,
              icon: const Icon(Icons.attach_file),
              label: Text('Attach photos (${_photos.length}/3)'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _saving || _addingPhoto ? null : _submit,
              child: Text(_saving ? 'Sending…' : 'Send request'),
            ),
          ],
        ),
      ),
    ),
  );
}

class PassengerSupportRequests extends StatefulWidget {
  const PassengerSupportRequests({super.key, required this.api});

  final EfataApiClient api;

  @override
  State<PassengerSupportRequests> createState() =>
      _PassengerSupportRequestsState();
}

class _PassengerSupportRequestsState extends State<PassengerSupportRequests> {
  late Future<Map<String, dynamic>> _page = widget.api.readSupport();
  int _number = 1;

  void _load(int number) {
    setState(() {
      _number = number;
      _page = widget.api.readSupport(page: number);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('My support requests'),
      actions: [
        IconButton(
          tooltip: 'Refresh requests',
          onPressed: () => _load(_number),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _page,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => _load(_number),
              child: const Text('Could not load requests. Try again'),
            ),
          );
        }
        final requests = _records(snapshot.data?['requests']);
        if (requests.isEmpty && _number == 1) {
          return const Center(child: Text('No support requests yet'));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final request in requests)
              Card(
                child: ListTile(
                  title: Text(request['subject'].toString()),
                  subtitle: Text(
                    '${request['reference']} · ${supportStatus(request['status'])}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SupportThread(
                          api: widget.api,
                          id: request['id'] as String,
                        ),
                      ),
                    );
                    if (mounted) _load(_number);
                  },
                ),
              ),
            if (_number > 1)
              TextButton(
                onPressed: () => _load(_number - 1),
                child: const Text('Previous page'),
              ),
            if (snapshot.data?['nextPage'] is int)
              TextButton(
                onPressed: () => _load(_number + 1),
                child: const Text('Next page'),
              ),
          ],
        );
      },
    ),
  );
}

class SupportThread extends StatefulWidget {
  const SupportThread({super.key, required this.api, required this.id});

  final EfataApiClient api;
  final String id;

  @override
  State<SupportThread> createState() => _SupportThreadState();
}

class _SupportThreadState extends State<SupportThread> {
  final _reply = TextEditingController();
  late Future<Map<String, dynamic>> _thread = widget.api.readSupport(
    id: widget.id,
  );
  bool _sending = false;
  int _messagePage = 1;
  String? _pendingId;
  String? _pendingBody;

  void _reload([int messagePage = 1]) => setState(() {
    _messagePage = messagePage;
    _thread = widget.api.readSupport(id: widget.id, messagePage: messagePage);
  });

  Future<void> _send() async {
    final body = _reply.text.trim();
    if (body.isEmpty || _sending) return;
    if (_pendingBody != body) {
      _pendingId = newSupportRequestId();
      _pendingBody = body;
    }
    setState(() => _sending = true);
    try {
      await widget.api.writeSupport({
        'action': 'reply',
        'requestId': widget.id,
        'id': _pendingId,
        'body': body,
      });
      if (!mounted) return;
      _reply.clear();
      _pendingBody = null;
      _reload();
    } on EfataApiException catch (error) {
      if (!mounted) return;
      if (error.code == 'support_request_resolved') {
        _notice(context, 'This request has been resolved.');
        _reload();
      } else {
        _notice(context, 'Could not send your reply. Try again.');
      }
    } catch (_) {
      if (mounted) _notice(context, 'Could not send your reply. Try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Support request'),
      actions: [
        IconButton(
          tooltip: 'Refresh conversation',
          onPressed: _sending ? null : () => _reload(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<Map<String, dynamic>>(
        future: _thread,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data?['request'] is! Map) {
            return Center(
              child: TextButton(
                onPressed: () => _reload(),
                child: const Text('Could not load the request. Try again'),
              ),
            );
          }
          final request = snapshot.data!['request'] as Map;
          final messages = _records(snapshot.data!['messages']);
          final colors = Theme.of(context).colorScheme;
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      request['subject'].toString(),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${request['reference']} · ${supportStatus(request['status'])}',
                    ),
                    if (request['pickup'] != null && request['dropoff'] != null)
                      Text('${request['pickup']} → ${request['dropoff']}'),
                    const SizedBox(height: 12),
                    if (snapshot.data!['nextMessagePage'] is int)
                      TextButton(
                        onPressed: () => _reload(_messagePage + 1),
                        child: const Text('Older messages'),
                      ),
                    if (_messagePage > 1)
                      TextButton(
                        onPressed: () => _reload(_messagePage - 1),
                        child: const Text('Newer messages'),
                      ),
                    for (final message in messages)
                      Align(
                        alignment: message['senderRole'] == 'admin'
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: Card(
                          color: message['senderRole'] == 'admin'
                              ? colors.surfaceContainerHigh
                              : colors.primaryContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  message['senderRole'] == 'admin'
                                      ? 'Efata staff'
                                      : 'You',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                Text(message['body'].toString()),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (_messagePage == 1 && request['photos'] is List)
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final photo
                              in (request['photos'] as List)
                                  .whereType<String>())
                            if (photo.startsWith('data:image/'))
                              Image.memory(
                                base64Decode(photo.split(',').last),
                                width: 84,
                                height: 84,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    const Icon(Icons.broken_image_outlined),
                              ),
                        ],
                      ),
                  ],
                ),
              ),
              if (request['status'] != 'resolved')
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _reply,
                          enabled: !_sending,
                          maxLength: 2000,
                          decoration: const InputDecoration(
                            labelText: 'Reply to Efata staff',
                            counterText: '',
                          ),
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Send reply',
                        onPressed: _sending ? null : _send,
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
