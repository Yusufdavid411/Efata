import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/services/google_route_service.dart';

LatLng transportParkPoint(Map<String, dynamic> park) =>
    LatLng((park['lat'] as num).toDouble(), (park['lng'] as num).toDouble());

String transportDriveEstimate(GoogleRouteResult route) =>
    'About ${math.max(1, route.durationMinutes)} min by road · ${route.distanceKm.toStringAsFixed(1)} km';

LatLngBounds? transportDirectionsBounds(Iterable<LatLng> points) {
  if (points.isEmpty) return null;
  var south = points.first.latitude;
  var north = south;
  var west = points.first.longitude;
  var east = west;
  for (final p in points) {
    south = math.min(south, p.latitude);
    north = math.max(north, p.latitude);
    west = math.min(west, p.longitude);
    east = math.max(east, p.longitude);
  }
  if ((north - south).abs() < .0002) {
    north += .0001;
    south -= .0001;
  }
  if ((east - west).abs() < .0002) {
    east += .0001;
    west -= .0001;
  }
  return LatLngBounds(
    southwest: LatLng(south, west),
    northeast: LatLng(north, east),
  );
}

const double transportLocationHue = BitmapDescriptor.hueRed;

double transportParkHue(int index) {
  const hues = [210.0, 130.0, 275.0, 43.0, 175.0, 310.0, 85.0, 235.0];
  return hues[index % hues.length];
}

Future<LatLng> transportDeviceLocation() async {
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission != LocationPermission.always &&
      permission != LocationPermission.whileInUse) {
    throw StateError('Location permission unavailable');
  }
  final result = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.best,
      timeLimit: Duration(seconds: 12),
    ),
  );
  return LatLng(result.latitude, result.longitude);
}

class TransportDirectionsScreen extends StatefulWidget {
  const TransportDirectionsScreen({
    super.key,
    required this.parks,
    required this.stateName,
    this.location,
    this.selectedPark,
    this.title,
  });
  final List<Map<String, dynamic>> parks;
  final String stateName;
  final String? title;
  final LatLng? location;
  final Map<String, dynamic>? selectedPark;

  @override
  State<TransportDirectionsScreen> createState() =>
      _TransportDirectionsScreenState();
}

class _TransportDirectionsScreenState extends State<TransportDirectionsScreen> {
  Map<String, dynamic>? _selected;
  GoogleRouteResult? _route;
  bool _routing = false;
  String? _issue;
  int _request = 0;
  GoogleMapController? _map;
  LatLng? _location;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _location = widget.location;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (widget.selectedPark case final park?) await _select(park);
      if (mounted && _location == null) await _useLocation();
    });
  }

  List<Map<String, dynamic>> get _parks => [
    ...widget.parks,
    if (_selected case final wanted?)
      if (!widget.parks.any((park) => park['id'] == wanted['id'])) wanted,
  ];

  Future<void> _frame() async {
    final controller = _map;
    if (controller == null) return;
    final origin = _location;
    final target = _selected;
    final points = [
      if (origin != null) origin,
      ..._parks.map(transportParkPoint),
      if (target != null) transportParkPoint(target),
      ...?_route?.points,
    ];
    if (points.isEmpty) return;
    final update = points.length == 1
        ? CameraUpdate.newLatLngZoom(points.first, 15)
        : CameraUpdate.newLatLngBounds(transportDirectionsBounds(points)!, 52);
    try {
      await controller.animateCamera(update);
    } catch (_) {
      // The platform map can be disposed while directions are loading.
    }
  }

  Future<void> _select(Map<String, dynamic> park, {bool force = false}) async {
    if (!force &&
        _selected?['id'] == park['id'] &&
        (_routing || _route != null))
      return;
    final request = ++_request;
    final origin = _location;
    setState(() {
      _selected = park;
      _route = null;
      _routing = origin != null;
      _issue = null;
    });
    await _frame();
    if (!mounted || origin == null || request != _request) return;
    GoogleRouteResult? route;
    try {
      route = await GoogleRouteService.routeBetween(
        pickup: origin,
        dropoff: transportParkPoint(park),
      ).timeout(const Duration(seconds: 10));
    } catch (_) {
      // Directions must never fabricate a road route or time.
    }
    if (!mounted || request != _request) return;
    setState(() {
      _route = route;
      _routing = false;
      if (route == null) _issue = 'Road directions aren’t available right now.';
    });
    await _frame();
  }

  Future<void> _useLocation() async {
    setState(() => _locating = true);
    try {
      final location = await transportDeviceLocation();
      if (!mounted) return;
      setState(() => _location = location);
      if (_selected case final park?) {
        await _select(park, force: true);
      } else {
        await _frame();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location unavailable. You can still select a park.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final location = _location;
    final color = Theme.of(context).colorScheme;
    final initial = selected != null
        ? transportParkPoint(selected)
        : location ??
              (_parks.isEmpty
                  ? const LatLng(9.0765, 7.3986)
                  : transportParkPoint(_parks.first));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? 'Parks in ${widget.stateName}'),
        actions: [
          IconButton(
            tooltip: 'Use my location',
            onPressed: _locating ? null : _useLocation,
            icon: const Icon(Icons.my_location),
          ),
          IconButton(
            tooltip: 'Show map pins',
            onPressed: _frame,
            icon: const Icon(Icons.center_focus_strong),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_parks.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: DropdownButton<String>(
                  isExpanded: true,
                  hint: const Text('Choose a park for directions'),
                  value: selected?['id'].toString(),
                  items: _parks
                      .map(
                        (park) => DropdownMenuItem(
                          value: park['id'].toString(),
                          child: Text(
                            park['name'].toString(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (id) {
                    if (id != null)
                      _select(
                        _parks.firstWhere((p) => p['id'].toString() == id),
                      );
                  },
                ),
              ),
            Expanded(
              child: GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: initial,
                  zoom: 13,
                ),
                onMapCreated: (controller) {
                  _map = controller;
                  _frame();
                },
                myLocationButtonEnabled: false,
                mapToolbarEnabled: false,
                zoomControlsEnabled: false,
                style:
                    '[{"featureType":"poi","stylers":[{"visibility":"off"}]},{"featureType":"transit","stylers":[{"visibility":"off"}]}]',
                markers: {
                  if (location != null)
                    Marker(
                      markerId: const MarkerId('passenger-location'),
                      position: location,
                      infoWindow: const InfoWindow(title: 'Your location'),
                      zIndexInt: 3,
                      icon: BitmapDescriptor.defaultMarkerWithHue(
                        transportLocationHue,
                      ),
                    ),
                  for (final (index, park) in _parks.indexed)
                    Marker(
                      markerId: MarkerId(park['id'].toString()),
                      position: transportParkPoint(park),
                      infoWindow: InfoWindow(title: park['name'].toString()),
                      zIndexInt: selected?['id'] == park['id'] ? 2 : 1,
                      icon: BitmapDescriptor.defaultMarkerWithHue(
                        transportParkHue(index),
                      ),
                      onTap: () => _select(park),
                    ),
                },
                polylines: {
                  if (_route case final route?)
                    Polyline(
                      polylineId: const PolylineId('road-to-park'),
                      points: route.points,
                      color: color.primary,
                      width: 6,
                    ),
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected != null) ...[
                    Text(
                      selected['name'].toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${selected['operatorName']} · ${selected['address']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    if (_routing)
                      const Text('Finding a road route…')
                    else if (_route case final route?)
                      Text(transportDriveEstimate(route))
                    else if (location == null)
                      const Text(
                        'Tap Use my location to get a road estimate from where you are.',
                      )
                    else if (_issue != null)
                      Row(
                        children: [
                          Expanded(child: Text(_issue!)),
                          TextButton(
                            onPressed: () => _select(selected, force: true),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                  ] else
                    Text(
                      location == null
                          ? 'Choose a park, or tap Use my location to see where you are.'
                          : 'The red pin is your location. Tap a park to see its route and travel time.',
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
