import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'transport_directions_screen.dart';

typedef PassengerBookingsRead =
    Future<Map<String, dynamic>> Function({String scope, int page});
typedef PassengerBookingCommunicationsRead =
    Future<Map<String, dynamic>> Function(String reference);
typedef PassengerBookingMessageSend =
    Future<Map<String, dynamic>> Function({
      required String reference,
      required String body,
      required String clientKey,
    });

String _messageKey() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return [
    hex.substring(0, 8),
    hex.substring(8, 12),
    hex.substring(12, 16),
    hex.substring(16, 20),
    hex.substring(20),
  ].join('-');
}

List<Map<String, dynamic>> _maps(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is Map) Map<String, dynamic>.from(item),
];

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

final class PassengerBooking {
  PassengerBooking(this.data);
  final Map<String, dynamic> data;

  String get reference => _text(data['reference'])!;
  String get status => _text(data['status']) ?? 'unknown';
  String get statusLabel => switch (status) {
    'scheduled' => 'Confirmed · Scheduled',
    'departed' => 'Departed',
    'completed' => 'Completed',
    'cancelled' => 'Cancelled',
    'expired' => 'Expired',
    _ => 'Status unavailable',
  };
  bool get active =>
      data['active'] == true && (status == 'scheduled' || status == 'departed');
  bool get archived =>
      data['active'] == false &&
      const {'departed', 'completed', 'cancelled', 'expired'}.contains(status);
  String? get company => _text(data['companyName']);
  String? get parkName => _text(data['parkName']);
  String? get parkAddress => _text(data['parkAddress']);
  String? get destination => _text(data['destination']);
  String? get vehicle => _text(data['vehicle']);
  DateTime? get departure =>
      DateTime.tryParse(_text(data['departureAt']) ?? '')?.toUtc();
  DateTime? get boarding =>
      DateTime.tryParse(_text(data['boardingAt']) ?? '')?.toUtc();

  static List<PassengerBooking> read(Object? rows) => [
    for (final row in _maps(rows))
      if (_text(row['reference']) != null) PassengerBooking(row),
  ];

  LatLng? get parkPoint {
    final lat = double.tryParse('${data['parkLat']}');
    final lng = double.tryParse('${data['parkLng']}');
    if (lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180) {
      return null;
    }
    return LatLng(lat, lng);
  }

  Map<String, dynamic>? get directionsPark {
    final point = parkPoint;
    if (point == null) return null;
    return {
      'id': data['parkId'] ?? reference,
      'name': parkName ?? 'Departure park',
      'operatorName': company ?? 'Transport company',
      'address': parkAddress ?? '',
      'lat': point.latitude,
      'lng': point.longitude,
    };
  }
}

String _tripTime(BuildContext context, DateTime? time) {
  if (time == null) return 'Not available';
  final wat = time.toUtc().add(const Duration(hours: 1));
  final material = MaterialLocalizations.of(context);
  return '${material.formatFullDate(wat)} · '
      '${material.formatTimeOfDay(TimeOfDay.fromDateTime(wat), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))} WAT';
}

/// Reads only authenticated, confirmed bookings; it never uses a checkout
/// response, a local hold, or device time to invent a confirmed/archived trip.
class PassengerBookingsSection extends StatefulWidget {
  const PassengerBookingsSection({
    super.key,
    required this.readBookings,
    required this.readCommunications,
    required this.sendMessage,
    this.refreshVersion = 0,
    this.refreshInterval = const Duration(minutes: 1),
  });

  final PassengerBookingsRead readBookings;
  final PassengerBookingCommunicationsRead readCommunications;
  final PassengerBookingMessageSend sendMessage;
  final int refreshVersion;
  final Duration refreshInterval;

  @override
  State<PassengerBookingsSection> createState() =>
      _PassengerBookingsSectionState();
}

class _PassengerBookingsSectionState extends State<PassengerBookingsSection>
    with WidgetsBindingObserver {
  List<PassengerBooking>? _active;
  bool _failed = false;
  Timer? _timer;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTimer();
    unawaited(_load());
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(widget.refreshInterval, (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_load());
      }
    });
  }

  @override
  void didUpdateWidget(PassengerBookingsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshInterval != widget.refreshInterval) _startTimer();
    if (oldWidget.refreshVersion != widget.refreshVersion) unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final response = await widget.readBookings(scope: 'active', page: 1);
      if (!mounted || generation != _generation) return;
      final rows = PassengerBooking.read(response['bookings']);
      setState(() {
        _active = rows.where((booking) => booking.active).toList();
        _failed = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _active = null;
        _failed = true;
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _open(PassengerBooking booking) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PassengerBookingDetailsScreen(
          booking: booking,
          readCommunications: widget.readCommunications,
          sendMessage: widget.sendMessage,
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final active = _active ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Interstate trips', style: Theme.of(context).textTheme.titleLarge),
        if (_failed)
          TextButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Couldn’t load trips. Retry'),
          ),
        for (final booking in active)
          _PassengerBookingTile(
            key: ValueKey(booking.reference),
            booking: booking,
            onTap: () => _open(booking),
          ),
        TextButton.icon(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => PassengerTripHistoryScreen(
                readBookings: widget.readBookings,
                readCommunications: widget.readCommunications,
                sendMessage: widget.sendMessage,
              ),
            ),
          ),
          icon: const Icon(Icons.history),
          label: const Text('Trip history'),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _PassengerBookingTile extends StatelessWidget {
  const _PassengerBookingTile({
    super.key,
    required this.booking,
    required this.onTap,
  });
  final PassengerBooking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      leading: const Icon(Icons.directions_bus_outlined),
      title: Text(booking.destination ?? booking.company ?? 'Interstate trip'),
      subtitle: Text(
        [
          booking.parkName ?? booking.parkAddress ?? 'Park not available',
          _tripTime(context, booking.departure),
          booking.statusLabel,
        ].join('\n'),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}

class PassengerTripHistoryScreen extends StatefulWidget {
  const PassengerTripHistoryScreen({
    super.key,
    required this.readBookings,
    required this.readCommunications,
    required this.sendMessage,
  });
  final PassengerBookingsRead readBookings;
  final PassengerBookingCommunicationsRead readCommunications;
  final PassengerBookingMessageSend sendMessage;

  @override
  State<PassengerTripHistoryScreen> createState() =>
      _PassengerTripHistoryScreenState();
}

class _PassengerTripHistoryScreenState
    extends State<PassengerTripHistoryScreen> {
  final _history = <String, PassengerBooking>{};
  int? _nextPage = 1;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final page = _nextPage;
    if (_loading || page == null) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await widget.readBookings(scope: 'history', page: page);
      if (!mounted) return;
      final rows = PassengerBooking.read(result['bookings']);
      final nextPage = result['nextPage'];
      setState(() {
        for (final row in rows.where((row) => row.archived)) {
          _history[row.reference] = row;
        }
        _nextPage = nextPage is int && nextPage > page ? nextPage : null;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Trip history')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_history.isEmpty && !_loading && !_failed && _nextPage == null)
          const Text('No past interstate trips.'),
        for (final booking in _history.values)
          _PassengerBookingTile(
            key: ValueKey(booking.reference),
            booking: booking,
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => PassengerBookingDetailsScreen(
                  booking: booking,
                  readCommunications: widget.readCommunications,
                  sendMessage: widget.sendMessage,
                ),
              ),
            ),
          ),
        if (_loading) const LinearProgressIndicator(),
        if (_failed)
          TextButton(
            onPressed: _load,
            child: const Text('Retry loading trips'),
          ),
        if (!_loading && !_failed && _nextPage != null)
          TextButton(onPressed: _load, child: const Text('Load more trips')),
      ],
    ),
  );
}

class PassengerBookingDetailsScreen extends StatefulWidget {
  const PassengerBookingDetailsScreen({
    super.key,
    required this.booking,
    required this.readCommunications,
    required this.sendMessage,
  });
  final PassengerBooking booking;
  final PassengerBookingCommunicationsRead readCommunications;
  final PassengerBookingMessageSend sendMessage;

  @override
  State<PassengerBookingDetailsScreen> createState() =>
      _PassengerBookingDetailsScreenState();
}

class _PassengerBookingDetailsScreenState
    extends State<PassengerBookingDetailsScreen> {
  final _message = TextEditingController();
  Map<String, dynamic>? _updates;
  bool _loading = false;
  bool _loadFailed = false;
  bool _sending = false;
  String? _sendError;
  String? _pendingBody;
  String? _pendingKey;

  Map<String, dynamic>? get _remoteBooking {
    final row = _updates?['booking'];
    return row is Map && row['reference'] == widget.booking.reference
        ? Map<String, dynamic>.from(row)
        : null;
  }

  bool get _canSend =>
      widget.booking.active &&
      !_loadFailed &&
      _remoteBooking?['canSend'] == true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final updates = await widget.readCommunications(widget.booking.reference);
      final booking = updates['booking'];
      if (booking is! Map || booking['reference'] != widget.booking.reference) {
        throw const FormatException('Mismatched booking response');
      }
      if (mounted) setState(() => _updates = updates);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (_sending || !_canSend || text.isEmpty) return;
    if (text != _pendingBody) {
      _pendingBody = text;
      _pendingKey = _messageKey();
    }
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      await widget.sendMessage(
        reference: widget.booking.reference,
        body: text,
        clientKey: _pendingKey!,
      );
      if (!mounted) return;
      _message.clear();
      _pendingBody = null;
      _pendingKey = null;
      await _load();
    } catch (_) {
      if (mounted) {
        setState(() => _sendError = 'Couldn’t send your message. Try again.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _entry(Map<String, dynamic> row, {bool announcement = false}) {
    final title = announcement
        ? widget.booking.company ?? 'Company update'
        : row['authorKind'] == 'passenger'
        ? 'You'
        : widget.booking.company ?? 'Transport company';
    final text = _text(row['body']);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: text == null ? null : Text(text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final records = _maps(_updates?['messages']);
    final announcements = records.where(
      (row) => row['kind'] == 'notice' && row['authorKind'] == 'company',
    );
    final messages = records.where((row) => row['kind'] == 'message');
    final status = _remoteBooking?['tripStatus'];
    final statusLabel =
        const {'departed', 'completed', 'cancelled'}.contains(status)
        ? PassengerBooking({'status': status}).statusLabel
        : booking.statusLabel;
    final heading = Theme.of(context).textTheme.titleMedium;
    final park = booking.directionsPark;
    return Scaffold(
      appBar: AppBar(title: const Text('Trip details')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            booking.destination ?? 'Interstate trip',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(statusLabel),
          if (booking.company case final company?) Text(company),
          if (booking.vehicle case final vehicle?) Text(vehicle),
          const SizedBox(height: 12),
          Text('Departure park', style: heading),
          Text(booking.parkName ?? booking.parkAddress ?? 'Park not available'),
          if (booking.parkName != null && booking.parkAddress != null)
            Text(booking.parkAddress!),
          Text('Departure: ${_tripTime(context, booking.departure)}'),
          if (booking.boarding != null)
            Text('Boarding: ${_tripTime(context, booking.boarding)}'),
          SelectableText('Booking reference: ${booking.reference}'),
          if (park != null)
            FilledButton.tonalIcon(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => TransportDirectionsScreen(
                    parks: [park],
                    selectedPark: park,
                    stateName: '',
                    title: 'Directions to your park',
                  ),
                ),
              ),
              icon: const Icon(Icons.directions_outlined),
              label: const Text('Directions to this park'),
            ),
          if (park == null)
            const Text('The company hasn’t provided a map pin for this park.'),
          const Divider(height: 32),
          Row(
            children: [
              Expanded(child: Text('Company announcements', style: heading)),
              IconButton(
                tooltip: 'Refresh trip updates',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (_loading) const LinearProgressIndicator(),
          if (_loadFailed)
            const Text('Couldn’t load trip updates. Tap Refresh to retry.'),
          if (_updates != null && announcements.isEmpty)
            const Text('No announcements yet.'),
          for (final row in announcements) _entry(row, announcement: true),
          const SizedBox(height: 16),
          Text('Messages', style: heading),
          if (_updates != null && messages.isEmpty)
            const Text('No messages yet.'),
          for (final row in messages) _entry(row),
          if (_canSend) ...[
            TextField(
              controller: _message,
              enabled: !_sending,
              minLines: 1,
              maxLines: 4,
              maxLength: 1600,
              decoration: const InputDecoration(
                labelText: 'Message the transport company',
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_sendError case final error?) Text(error),
            FilledButton(
              onPressed: _sending || _message.text.trim().isEmpty
                  ? null
                  : _send,
              child: Text(_sending ? 'Sending…' : 'Send message'),
            ),
          ] else if (!booking.active || _remoteBooking?['canSend'] == false)
            const Text('Messages for past or closed trips are read-only.'),
        ],
      ),
    );
  }
}
