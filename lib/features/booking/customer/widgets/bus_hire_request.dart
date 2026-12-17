import '../../../../shared/widgets/service_vehicle_preview.dart';
import 'package:flutter/material.dart';
import '../../../../core/services/efata_api_client.dart';
import '../../../../shared/navigation/dashboard_stage.dart';
import '../passenger_support_requests.dart';

/// A quote is a conversation with staff. No vehicle or price is guaranteed.
class BusHireRequest extends StatefulWidget {
  const BusHireRequest({
    super.key,
    required this.route,
    required this.departure,
    required this.schedule,
  });
  final String? route;
  final DateTime? departure;
  final VoidCallback schedule;
  @override
  State<BusHireRequest> createState() => _BusHireRequestState();
}

class _BusHireRequestState extends State<BusHireRequest> {
  final _id = newSupportRequestId();
  final _form = GlobalKey<FormState>();
  final _people = TextEditingController();
  final _notes = TextEditingController();
  String _purpose = 'Group outing';
  DateTime? _returnAt;
  bool _return = false, _sending = false;
  String? _error, _sent;

  @override
  void dispose() {
    _people.dispose();
    _notes.dispose();
    super.dispose();
  }

  String _when(DateTime date) {
    final local = MaterialLocalizations.of(context);
    return '${local.formatMediumDate(date)} ${date.year} · ${TimeOfDay.fromDateTime(date).format(context)}';
  }

  Future<void> _pickReturn() async {
    final depart = widget.departure;
    if (depart == null) {
      widget.schedule();
      return;
    }
    final day = await showDatePicker(
      context: context,
      firstDate: depart,
      lastDate: depart.add(const Duration(days: 365)),
      initialDate: depart,
      helpText: 'Return date',
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(depart.add(const Duration(hours: 4))),
      helpText: 'Return pickup',
    );
    if (time == null || !mounted) return;
    final date = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    setState(() {
      _returnAt = date;
      _error = date.isAfter(depart)
          ? null
          : 'Choose a return time after departure.';
    });
  }

  Future<void> _submit() async {
    if (_sending || _sent != null || !_form.currentState!.validate()) return;
    final departure = widget.departure;
    final route = widget.route;
    if (route == null) {
      setState(() => _error = 'Choose pickup and destination on the map.');
      return;
    }
    if (departure == null || !departure.isAfter(DateTime.now())) {
      setState(() => _error = 'Choose a future pickup time.');
      widget.schedule();
      return;
    }
    if (_return && _returnAt?.isAfter(departure) != true) {
      setState(() => _error = 'Choose a return time after departure.');
      return;
    }
    final body = [
      'Executive Bus Hire • $_purpose',
      'Passengers: ${_people.text.trim()}',
      route,
      'Depart (UTC): ${departure.toUtc().toIso8601String()}',
      if (_return)
        'Return (UTC): ${_returnAt!.toUtc().toIso8601String()}'
      else
        'One way',
      if (_notes.text.trim().isNotEmpty) 'Notes: ${_notes.text.trim()}',
    ].join('\n');
    if (body.length > 2000) {
      setState(() => _error = 'Please shorten the addresses or notes.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final id = await EfataApiClient.instance.writeSupport({
        'action': 'create',
        'id': _id,
        'topic': 'other',
        'subject': 'Executive Bus Hire • $_purpose',
        'body': body,
        'photos': <String>[],
      });
      if (mounted) setState(() => _sent = id);
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Could not send your quote request. Check your connection and retry.',
        );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent case final id?)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ServiceVehiclePreview(service: 'bus_hire'),
          const ListTile(
            leading: Icon(Icons.check_circle_outline),
            title: Text('Quote requested'),
            subtitle: Text(
              'Follow replies in My support requests. Your bus is awaiting confirmation.',
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) =>
                    SupportThread(api: EfataApiClient.instance, id: id),
              ),
            ),
            child: const Text('View request'),
          ),
          TextButton(
            onPressed: () => DashboardStage.dismiss(context),
            child: const Text('Done'),
          ),
        ],
      );
    return AbsorbPointer(
      absorbing: _sending,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ServiceVehiclePreview(service: 'bus_hire'),
            Text(
              'Plan your group trip',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'Efata staff will confirm availability and price in My support requests. No payment is taken here.',
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _purpose,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Trip purpose'),
              items: [
                for (final p in [
                  'Group outing',
                  'Church or outreach',
                  'Conference',
                  'School trip',
                  'Wedding',
                  'Other',
                ])
                  DropdownMenuItem(value: p, child: Text(p)),
              ],
              onChanged: (p) => setState(() => _purpose = p!),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _people,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Passenger count'),
              validator: (s) => (int.tryParse(s?.trim() ?? '') ?? 0) < 1
                  ? 'Enter the number of people travelling.'
                  : null,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_month_outlined),
              title: Text(
                widget.departure == null
                    ? 'Choose pickup time'
                    : _when(widget.departure!),
              ),
              onTap: widget.schedule,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Return trip'),
              value: _return,
              onChanged: (v) => setState(() => _return = v),
            ),
            if (_return)
              OutlinedButton(
                onPressed: _pickReturn,
                child: Text(
                  _returnAt == null ? 'Choose return time' : _when(_returnAt!),
                ),
              ),
            TextField(
              controller: _notes,
              maxLength: 700,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Extra stops, luggage or other needs',
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              onPressed: _sending ? null : _submit,
              child: Text(_sending ? 'Sending…' : 'Request a quote'),
            ),
          ],
        ),
      ),
    );
  }
}
