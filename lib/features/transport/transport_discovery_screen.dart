import '../../shared/widgets/service_vehicle_preview.dart';
import 'package:logistics_app/shared/navigation/dashboard_stage.dart';
import 'package:flutter/material.dart';
import '../../core/services/location_service.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/services/efata_api_client.dart';
import '../../core/services/google_route_service.dart';

import 'cargo_quote_screen.dart';
import 'transport_ticket_checkout.dart';
import 'transport_directions_screen.dart';

enum TransportService { passenger, cargo }

class TransportDiscoveryScreen extends StatefulWidget {
  const TransportDiscoveryScreen({super.key, required this.service});

  final TransportService service;

  @override
  State<TransportDiscoveryScreen> createState() =>
      _TransportDiscoveryScreenState();
}

class _TransportDiscoveryScreenState extends State<TransportDiscoveryScreen> {
  late Future<Map<String, dynamic>> _catalog = _read();
  String? _state;
  String? _destination;
  LatLng? _location;
  bool _locating = false;
  GoogleRouteResult? _route;
  String? _routeParkId;
  Future<GoogleRouteResult?>? _routeRequest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_locating) _useLocation(automatic: true);
    });
  }

  final _sheet = DraggableScrollableController();
  GoogleMapController? _map;

  bool get _passenger => widget.service == TransportService.passenger;

  Future<Map<String, dynamic>> _read() =>
      EfataApiClient.instance.discoverTransport(
        service: widget.service.name,
        state: _state,
        destinationState: _destination,
        lat: _location?.latitude,
        lng: _location?.longitude,
      );

  void _refresh() => setState(() {
    _route = null;
    _routeParkId = null;
    _routeRequest = null;
    _catalog = _read();
  });

  Future<void> _useLocation({bool automatic = false}) async {
    setState(() => _locating = true);
    try {
      if (automatic && LocationService.deferAutomaticRequests) return;
      final point = await transportDeviceLocation();
      if (!mounted) return;
      _location = point;
      if (!automatic) _state = null;
      _refresh();
    } catch (_) {
      if (mounted && !automatic)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Location unavailable. You can choose a state below.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  List<Map<String, dynamic>> _rows(Object? value) =>
      (value as List? ?? const []).whereType<Map<String, dynamic>>().toList();

  LatLng _parkPoint(Map<String, dynamic> park) =>
      LatLng((park['lat'] as num).toDouble(), (park['lng'] as num).toDouble());

  LatLng _geoPoint(List coords) =>
      LatLng((coords[1] as num).toDouble(), (coords[0] as num).toDouble());

  Future<GoogleRouteResult?>? _selectPark(Map<String, dynamic> park) {
    final location = _location;
    final id = park['id'].toString();
    final origin = location;
    final request = origin == null
        ? null
        : GoogleRouteService.routeBetween(
                pickup: origin,
                dropoff: _parkPoint(park),
              )
              .timeout(const Duration(seconds: 10), onTimeout: () => null)
              .then<GoogleRouteResult?>(
                (value) => value,
                onError: (Object _) => null,
              );
    setState(() {
      _route = null;
      _routeParkId = id;
      _routeRequest = request;
    });
    request?.then((value) {
      if (mounted && identical(_routeRequest, request)) {
        setState(() => _route = value);
      }
    });
    return request;
  }

  Future<void> _openPark(Map<String, dynamic> park, bool holdsEnabled) async {
    final info = _routeParkId == park['id'].toString()
        ? _routeRequest
        : _selectPark(park);
    final color = Theme.of(context).colorScheme;
    final departures = _rows(park['departures']);
    final result = showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: .62,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            ServiceVehiclePreview(service: _passenger ? 'travel' : 'cargo'),
            Text(
              park['name'].toString(),
              style: Theme.of(sheetContext).textTheme.headlineSmall,
            ),
            Text('${park['operatorName']} · ${park['affiliation']}'),
            Text(park['address'].toString()),
            if (info != null)
              FutureBuilder<GoogleRouteResult?>(
                future: info,
                builder: (_, snapshot) => Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    snapshot.connectionState == ConnectionState.waiting
                        ? 'Finding road directions…'
                        : snapshot.data == null
                        ? 'Road directions unavailable'
                        : transportDriveEstimate(snapshot.data!),
                    style: TextStyle(color: color.primary),
                  ),
                ),
              ),
            TextButton.icon(
              onPressed: () =>
                  Navigator.pop(sheetContext, {'directions': true}),
              icon: const Icon(Icons.directions_outlined),
              label: const Text('Directions on full map'),
            ),
            const SizedBox(height: 16),
            if (!_passenger && park['_cargoQuotesEnabled'] == true)
              FilledButton(
                onPressed: () =>
                    Navigator.pop(sheetContext, {'cargoQuote': true}),
                child: const Text('Request a cargo quote'),
              )
            else if (!_passenger)
              const Text(
                'Online cargo quotes are not available for this park yet.',
              )
            else if (departures.isEmpty)
              const Text('No upcoming departures for this search.')
            else ...[
              for (final trip in departures)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.directions_bus_outlined),
                    title: Text(trip['destination'].toString()),
                    onTap: () => Navigator.pop(sheetContext, trip),
                    subtitle: Text(
                      '${trip['vehicle']} · available seats: ${trip['availableSeats'] ?? trip['capacity']}\n'
                      'Board ${_nigeriaTime(trip['boardingAt'])} · departs ${_nigeriaTime(trip['departureAt'])}',
                    ),
                    trailing: Text(
                      '₦${((trip['fareKobo'] as num) / 100).toStringAsFixed(2)}',
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
    final trip = await result;
    if (mounted && trip?['directions'] == true) {
      if (_location == null) await _useLocation();
      if (!mounted) return;
      final route = await _selectPark(park);
      if (!mounted) return;
      if (_sheet.isAttached)
        _sheet.animateTo(
          .24,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      final bounds = transportDirectionsBounds(
        route?.points ?? [if (_location != null) _location!, _parkPoint(park)],
      );
      if (bounds != null)
        _map?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 32));
      else
        _map?.animateCamera(CameraUpdate.newLatLngZoom(_parkPoint(park), 14));
      return;
    }
    if (mounted && trip?['cargoQuote'] == true) {
      final sent = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => CargoQuoteScreen(
            parkId: park['id'].toString(),
            park: park['name'].toString(),
          ),
        ),
      );
      if (mounted && sent == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Quote requested. Check My cargo quotes for the reply.',
            ),
          ),
        );
      }
      return;
    }
    if (mounted && trip != null) {
      final held = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => _DepartureReview(
            trip: trip,
            park: park['name'].toString(),
            departureTime: _nigeriaTime(trip['departureAt']),
            holdsEnabled: holdsEnabled,
            checkoutEnabled: park['_checkoutEnabled'] == true,
          ),
        ),
      );
      if (mounted && (held == true || park['_checkoutEnabled'] == true))
        _refresh();
    }
  }

  String _nigeriaTime(Object? value) {
    final time = DateTime.tryParse(
      value.toString(),
    )?.toUtc().add(const Duration(hours: 1));
    if (time == null) return '—';
    final date = MaterialLocalizations.of(context).formatShortDate(time);
    final clock = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(time));
    return '$date $clock WAT';
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  Widget _buildMap(Map? state, List<Map<String, dynamic>> parks) {
    final edge = (state?['bounds'] as List?)?.cast<num>();
    final color = Theme.of(context).colorScheme.primary;
    final current = _location;
    final pins = [if (current != null) current, ...parks.map(_parkPoint)];
    final preferredBounds = transportDirectionsBounds(pins);
    final target =
        pins.firstOrNull ??
        (edge == null
            ? const LatLng(9.0765, 7.3986)
            : LatLng((edge[1] + edge[3]) / 2, (edge[0] + edge[2]) / 2));
    return DashboardMapLayer(
      key: ValueKey((state?['code'], current, _destination)),
      map: GoogleMap(
        padding: EdgeInsets.only(
          top: 76,
          bottom: MediaQuery.sizeOf(context).height * .39,
        ),
        initialCameraPosition: CameraPosition(target: target, zoom: 8),
        onMapCreated: (map) {
          _map = map;
          if (pins.length <= 1) {
            map.animateCamera(CameraUpdate.newLatLngZoom(target, 14));
          } else if (preferredBounds != null) {
            map.animateCamera(
              CameraUpdate.newLatLngBounds(preferredBounds, 32),
            );
          }
        },
        myLocationEnabled: false,
        myLocationButtonEnabled: false,
        mapToolbarEnabled: false,
        zoomControlsEnabled: false,
        style:
            '[{"featureType":"poi","stylers":[{"visibility":"off"}]},{"featureType":"transit","stylers":[{"visibility":"off"}]}]',
        polygons: {
          if (state != null)
            Polygon(
              polygonId: const PolygonId('state-focus'),
              points: const [
                LatLng(0, -5),
                LatLng(0, 25),
                LatLng(20, 25),
                LatLng(20, -5),
              ],
              holes: (state['outlines'] as List)
                  .map(
                    (ring) => (ring as List)
                        .map((point) => _geoPoint(point as List))
                        .toList(),
                  )
                  .toList(),
              strokeWidth: 0,
              fillColor: color.withValues(alpha: .27),
            ),
        },
        markers: {
          if (current != null)
            Marker(
              markerId: const MarkerId('passenger-location'),
              position: current,
              infoWindow: const InfoWindow(title: 'Your location'),
              zIndexInt: 3,
              icon: BitmapDescriptor.defaultMarkerWithHue(transportLocationHue),
            ),
          for (final (index, park) in parks.indexed)
            Marker(
              markerId: MarkerId(park['id'].toString()),
              position: _parkPoint(park),
              infoWindow: InfoWindow(title: park['name'].toString()),
              icon: BitmapDescriptor.defaultMarkerWithHue(
                transportParkHue(index),
              ),
              onTap: () => _selectPark(park),
            ),
        },
        polylines: {
          if (_route case final route?)
            Polyline(
              polylineId: const PolylineId('selected-park'),
              points: route.points,
              color: color,
              width: 5,
            ),
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MapWorkspace(
    title: const Text('Parks near you'),
    actions: [
      if (!_passenger)
        FutureBuilder<Map<String, dynamic>>(
          future: _catalog,
          builder: (_, snapshot) => snapshot.data?['cargoQuotesEnabled'] == true
              ? IconButton(
                  tooltip: 'My cargo quotes',
                  icon: const Icon(Icons.list_alt),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const CargoQuoteHistoryScreen(),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
    ],
    body: FutureBuilder<Map<String, dynamic>>(
      future: _catalog,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return Center(
            child: FilledButton(
              onPressed: _refresh,
              child: const Text('Could not load transport parks. Try again.'),
            ),
          );
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final regions = _rows(snapshot.data!['regions']);
        final holdsEnabled = snapshot.data?['holdsEnabled'] == true;
        final parks = _rows(snapshot.data!['parks'])
            .map(
              (park) => {
                ...park,
                '_cargoQuotesEnabled':
                    snapshot.data?['cargoQuotesEnabled'] == true,
                '_checkoutEnabled': snapshot.data?['checkoutEnabled'] == true,
              },
            )
            .toList();
        final region = snapshot.data!['state'] as Map?;
        final selected = parks
            .where((park) => park['id'].toString() == _routeParkId)
            .firstOrNull;
        List<DropdownMenuItem<String>> options() => regions
            .map(
              (region) => DropdownMenuItem(
                value: region['code'] as String,
                child: Text(region['name'].toString()),
              ),
            )
            .toList();
        return Stack(
          children: [
            Positioned.fill(child: _buildMap(region, parks)),
            DashboardMotion(
              edge: AxisDirection.down,
              child: DraggableScrollableSheet(
                controller: _sheet,
                initialChildSize: .44,
                minChildSize: .13,
                maxChildSize: .94,
                builder: (context, controller) => Material(
                  elevation: 6,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  child: ListView(
                    controller: controller,
                    padding: const EdgeInsets.all(16),
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.outlineVariant,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _locating ? null : _useLocation,
                        icon: const Icon(Icons.my_location),
                        label: Text(
                          _locating ? 'Finding your state…' : 'Use my location',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        key: ValueKey(region?['code']),
                        initialValue: region?['code'] as String?,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Departure state',
                        ),
                        items: options(),
                        onChanged: (state) {
                          _state = state;
                          _refresh();
                        },
                      ),
                      if (_passenger) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _destination ?? '',
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Destination state',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('Any destination'),
                            ),
                            ...options(),
                          ],
                          onChanged: (state) {
                            _destination = state == '' ? null : state;
                            _refresh();
                          },
                        ),
                      ],
                      const SizedBox(height: 16),

                      if (_location != null)
                        const Text(
                          'Red pin: your location. Tap a park to select it.',
                        ),
                      if (selected != null) ...[
                        ListTile(
                          title: Text(selected['name'].toString()),
                          subtitle: FutureBuilder<GoogleRouteResult?>(
                            key: ValueKey(_routeRequest),
                            future: _routeRequest,
                            builder: (_, snapshot) => Text(
                              _location == null
                                  ? 'Turn on location for directions'
                                  : snapshot.connectionState ==
                                        ConnectionState.waiting
                                  ? 'Finding a road route…'
                                  : snapshot.data == null
                                  ? 'Road directions aren’t available right now.'
                                  : transportDriveEstimate(snapshot.data!),
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: () => _openPark(selected, holdsEnabled),
                            child: const Text('Details'),
                          ),
                        ),
                      ],
                      if (region == null)
                        const Text(
                          'Choose a departure state to find registered parks.',
                        )
                      else ...[
                        if (parks.isEmpty)
                          Text(
                            'No registered ${_passenger ? 'passenger' : 'cargo'} parks in ${region['name']} yet.',
                          ),
                        const SizedBox(height: 12),
                        for (final park in parks)
                          Card(
                            child: ListTile(
                              leading: const Icon(Icons.location_on_outlined),
                              title: Text(park['name'].toString()),
                              subtitle: Text(
                                '${park['address']}' +
                                    (park['distanceKm'] is num
                                        ? ' · ${(park['distanceKm'] as num).toStringAsFixed(1)} km away'
                                        : ''),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _openPark(park, holdsEnabled),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _DepartureReview extends StatefulWidget {
  const _DepartureReview({
    required this.trip,
    required this.park,
    required this.departureTime,
    required this.holdsEnabled,
    required this.checkoutEnabled,
  });

  final Map<String, dynamic> trip;
  final String park;
  final String departureTime;
  final bool holdsEnabled;
  final bool checkoutEnabled;

  @override
  State<_DepartureReview> createState() => _DepartureReviewState();
}

class _DepartureReviewState extends State<_DepartureReview> {
  Object selection = 1;
  bool saving = false;
  bool checkoutStarted = false;
  String? message;

  int get capacity => widget.trip['capacity'] as int;
  int get available => (widget.trip['availableSeats'] ?? capacity) as int;
  int get seats => selection == 'whole' ? capacity : selection as int;
  int get total => seats * (widget.trip['fareKobo'] as int);

  Future<Map<String, dynamic>> _prepareCheckout() async {
    final api = EfataApiClient.instance;
    final departureId = widget.trip['id'].toString();
    setState(() => checkoutStarted = true);
    try {
      try {
        await api.holdTransportSeats(
          departureId: departureId,
          selection: selection,
        );
      } on EfataApiException catch (error) {
        if (!const {
          'transport_checkout_in_progress',
          'transport_ticket_already_confirmed',
        }.contains(error.code))
          rethrow;
      }
      return await api.startTransportCheckout(departureId);
    } catch (_) {
      if (mounted) setState(() => checkoutStarted = false);
      rethrow;
    }
  }

  Future<void> _hold() async {
    setState(() {
      saving = true;
      message = null;
    });
    try {
      final response = await EfataApiClient.instance.holdTransportSeats(
        departureId: widget.trip['id'].toString(),
        selection: selection,
      );
      if (!mounted) return;
      final hold = response['result'] as Map;
      final expiry = DateTime.parse(
        hold['expiresAt'] as String,
      ).toUtc().add(const Duration(hours: 1));
      final time = MaterialLocalizations.of(
        context,
      ).formatTimeOfDay(TimeOfDay.fromDateTime(expiry));
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Pilot hold created'),
          content: Text(
            'Your hold expires at $time WAT. No payment was taken.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(
        () => message = switch (error) {
          EfataApiException(code: 'transport_seats_unavailable') =>
            'Seat availability changed. Go back and check the latest departures.',
          EfataApiException(code: 'transport_departure_closed') =>
            'This departure has closed.',
          _ => 'We couldn’t create a hold. Please try again.',
        },
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Review departure')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            '${widget.park} → ${widget.trip['destination']}',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text('${widget.trip['vehicle']} · ${widget.departureTime}'),
          Text('$available of $capacity seats available'),
          const SizedBox(height: 24),
          DropdownButtonFormField<Object>(
            initialValue: selection,
            decoration: const InputDecoration(labelText: 'Booking option'),
            items: [
              DropdownMenuItem<Object>(
                value: 1,
                enabled: available >= 1,
                child: const Text('One seat'),
              ),
              DropdownMenuItem<Object>(
                value: 2,
                enabled: available >= 2,
                child: const Text('Two seats'),
              ),
              DropdownMenuItem<Object>(
                value: 'whole',
                enabled: available == capacity,
                child: const Text('Whole vehicle'),
              ),
            ],
            onChanged: saving || checkoutStarted
                ? null
                : (value) => setState(() => selection = value ?? 1),
          ),
          const SizedBox(height: 20),
          Text(
            'Total  ₦${(total / 100).toStringAsFixed(2)}',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          if (widget.checkoutEnabled)
            TransportTicketCheckout(
              prepare: _prepareCheckout,
              verify: EfataApiClient.instance.verifyTransportCheckout,
            )
          else if (widget.holdsEnabled)
            FilledButton(
              onPressed: saving || seats > available ? null : _hold,
              child: Text(saving ? 'Creating hold…' : 'Hold seats in pilot'),
            )
          else
            const Text('Online checkout is not available yet.'),
          if (message != null)
            Text(message!, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ),
    );
  }
}
