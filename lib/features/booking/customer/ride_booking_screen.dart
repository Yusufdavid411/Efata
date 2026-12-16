import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/models/efata_api_models.dart';
import '../../../core/services/efata_api_client.dart';
import '../../../core/services/google_route_service.dart';
import '../../../core/services/location_service.dart';
import '../../../core/services/place_suggestion_service.dart';
import '../../../shared/theme/efata_corners.dart';
import '../../../shared/theme/efata_palette.dart';
import '../../../shared/theme/efata_spacing.dart';
import '../../tracking/track_delivery_screen.dart';
import 'simple_order_form.dart';

class RideBookingScreen extends StatefulWidget {
  const RideBookingScreen({
    super.key,
    this.scheduleOnOpen = false,
    this.onlyClass,
    this.scheduledFor,
  });

  final bool scheduleOnOpen;
  final String? onlyClass;
  final DateTime? scheduledFor;

  @override
  State<RideBookingScreen> createState() => _RideBookingScreenState();
}

class _RideBookingScreenState extends State<RideBookingScreen> {
  _RidePlace? _pickup;
  _RidePlace? _dropoff;
  EfataRideQuote? _quote;
  GoogleRouteResult? _route;
  String? _selectedClass;
  String _paymentMethod = 'Cash';
  DateTime? _scheduledFor;
  bool _loadingRoute = false;
  bool _booking = false;
  String? _routeMessage;
  GoogleMapController? _mapController;
  final TextEditingController _locationSearch = TextEditingController();
  Timer? _searchDebounce;
  List<PlaceSuggestion> _suggestions = [];
  bool _editingPickup = false;
  bool _locationGranted = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _scheduledFor = widget.scheduledFor;
    unawaited(_initializePickup());
    if (widget.scheduleOnOpen && widget.scheduledFor == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_chooseSchedule());
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _locationSearch.dispose();
    super.dispose();
  }

  Future<void> _initializePickup() async {
    setState(() => _locating = true);
    final access = await LocationService.requestLocationAccess();
    if (!mounted) return;
    if (access != LocationAccessStatus.granted) {
      setState(() => _locating = false);
      return;
    }
    setState(() => _locationGranted = true);
    final position = await LocationService.getCurrentPosition();
    if (!mounted) return;
    if (position == null) {
      setState(() => _locating = false);
      return;
    }
    final place = _RidePlace(
      label: 'Current location',
      latitude: position.latitude,
      longitude: position.longitude,
    );
    setState(() {
      _pickup = place;
      _locating = false;
      _route = null;
      _quote = null;
      _routeMessage = null;
    });
    final controller = _mapController;
    if (controller != null) {
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(place.latitude, place.longitude), 15),
      );
    }
    if (_dropoff != null) await _loadRouteAndQuote();
  }

  void _setSearchText(String value) {
    _searchDebounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      setState(() => _suggestions = []);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 160), () {
      if (!mounted) return;
      setState(() => _suggestions = PlaceSuggestionService.suggestionsFor(query));
    });
  }

  Future<void> _selectSuggestion(PlaceSuggestion suggestion) async {
    final place = _RidePlace(
      label: suggestion.address,
      latitude: suggestion.latitude,
      longitude: suggestion.longitude,
    );
    FocusScope.of(context).unfocus();
    setState(() {
      if (_editingPickup) {
        _pickup = place;
      } else {
        _dropoff = place;
      }
      _editingPickup = false;
      _locationSearch.clear();
      _suggestions = [];
      _route = null;
      _quote = null;
      _routeMessage = null;
    });
    if (_pickup != null && _dropoff != null) await _loadRouteAndQuote();
  }

  Future<void> _onMapTap(LatLng point) async {
    final selectingPickup = _editingPickup || _pickup == null;
    final place = _RidePlace(
      label: selectingPickup ? 'Selected pickup location' : 'Selected destination',
      latitude: point.latitude,
      longitude: point.longitude,
    );
    setState(() {
      if (selectingPickup) {
        _pickup = place;
        _editingPickup = false;
      } else {
        _dropoff = place;
      }
      _locationSearch.clear();
      _suggestions = [];
      _route = null;
      _quote = null;
      _routeMessage = null;
    });
    if (_pickup != null && _dropoff != null) await _loadRouteAndQuote();
  }

  void _choosePlace({required bool pickup}) {
    setState(() {
      _editingPickup = pickup;
      _locationSearch.clear();
      _suggestions = [];
    });
  }

  Future<void> _loadRouteAndQuote() async {
    final pickup = _pickup;
    final dropoff = _dropoff;
    if (pickup == null || dropoff == null || _loadingRoute) return;
    setState(() {
      _loadingRoute = true;
      _routeMessage = null;
      _quote = null;
    });
    try {
      final route = await GoogleRouteService.routeBetween(
        pickup: LatLng(pickup.latitude, pickup.longitude),
        dropoff: LatLng(dropoff.latitude, dropoff.longitude),
      );
      if (route == null) {
        if (!mounted) return;
        setState(
          () => _routeMessage =
              'Route preview is unavailable. Try again when the map service is available.',
        );
        return;
      }
      if (!mounted) return;
      setState(() => _route = route);
      unawaited(_fitRoute(route));
      final availabilityResults = await Future.wait(
        ['standard', 'executive'].map(
          (rideClass) => EfataApiClient.instance.rideAvailability(
            pickupLat: pickup.latitude,
            pickupLng: pickup.longitude,
            rideClass: rideClass,
          ),
        ),
      );
      final availabilityByClass = <String, EfataRideAvailability>{
        for (var i = 0; i < availabilityResults.length; i++)
          ['standard', 'executive'][i]: availabilityResults[i],
      };
      final quote = await EfataApiClient.instance.quoteRide(
        pickup: pickup.label,
        pickupLat: pickup.latitude,
        pickupLng: pickup.longitude,
        dropoff: dropoff.label,
        dropoffLat: dropoff.latitude,
        dropoffLng: dropoff.longitude,
      );
      if (!mounted) return;
      final optionsWithAvailability = quote.options.map((option) {
        final availability = availabilityByClass[option.rideClass];
        return availability == null
            ? option
            : option.copyWith(
                nearbyDrivers: availability.driverCount,
                search: availability.search,
                searchRadiusKm: availability.radiusKm,
              );
      }).toList(growable: false);
      final usableOptions = widget.onlyClass == null
          ? optionsWithAvailability
          : optionsWithAvailability
                .where((option) => option.rideClass == widget.onlyClass)
                .toList();
      setState(() {
        _route = route;
        _quote = EfataRideQuote(
          id: quote.id,
          distanceMeters: quote.distanceMeters,
          durationSeconds: quote.durationSeconds,
          options: List<EfataRideOption>.unmodifiable(usableOptions),
        );
        _selectedClass = usableOptions
            .where((option) => !option.isBusy)
            .firstOrNull
            ?.rideClass;
      });
      unawaited(_fitRoute(route));
    } on EfataApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _routeMessage = switch (error.code) {
          'ride_pricing_unavailable' =>
            'Ride fares are not configured yet. Efata staff need to publish fares first.',
          'ride_routing_unavailable' =>
            'The route service is unavailable right now. Try again shortly.',
          'no_ride_classes_available' =>
            'No ride classes are available in this area yet.',
          _ =>
            'Ride options could not load. Check your connection and try again.',
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _routeMessage =
            'Ride options could not load. Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => _loadingRoute = false);
    }
  }

  Future<void> _fitRoute(GoogleRouteResult route) async {
    final controller = _mapController;
    if (controller == null || route.points.length < 2) return;
    var south = route.points.first.latitude;
    var north = south;
    var west = route.points.first.longitude;
    var east = west;
    for (final point in route.points.skip(1)) {
      if (point.latitude < south) south = point.latitude;
      if (point.latitude > north) north = point.latitude;
      if (point.longitude < west) west = point.longitude;
      if (point.longitude > east) east = point.longitude;
    }
    try {
      await controller.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(south, west),
            northeast: LatLng(north, east),
          ),
          48,
        ),
      );
    } catch (_) {
      // The route remains visible; bounds may not be ready during map creation.
    }
  }

  Future<void> _chooseSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledFor ?? DateTime(now.year, now.month, now.day),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _scheduledFor ?? now.add(const Duration(minutes: 30)),
      ),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!picked.isAfter(DateTime.now())) {
      _showMessage('Choose a future time. You can schedule for later today.');
      return;
    }
    setState(() => _scheduledFor = picked);
  }

  Future<void> _choosePayment() async {
    final method = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final method in const ['Cash', 'Bank Transfer'])
              ListTile(
                leading: Icon(
                  method == 'Cash'
                      ? Icons.payments_outlined
                      : Icons.account_balance_outlined,
                ),
                title: Text(method),
                trailing: method == _paymentMethod
                    ? const Icon(
                        Icons.check_circle,
                        color: EfataPalette.brandAccent,
                      )
                    : null,
                onTap: () => Navigator.pop(context, method),
              ),
          ],
        ),
      ),
    );
    if (method != null && mounted) setState(() => _paymentMethod = method);
  }

  Future<void> _reviewAndBook(EfataRideOption option) async {
    final quote = _quote;
    if (quote == null || option.isBusy || _booking) return;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _scheduledFor == null
                    ? 'Review your ride'
                    : 'Review scheduled ride',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              _ReviewLine(
                icon: Icons.circle_outlined,
                label: 'Pickup',
                value: _pickup?.label ?? '',
              ),
              const SizedBox(height: 10),
              _ReviewLine(
                icon: Icons.location_on_outlined,
                label: 'Destination',
                value: _dropoff?.label ?? '',
              ),
              const Divider(height: 26),
              _ReviewLine(
                icon: Icons.directions_car_outlined,
                label: 'Ride',
                value: option.name,
              ),
              _ReviewLine(
                icon: Icons.payments_outlined,
                label: 'Payment',
                value: _paymentMethod,
              ),
              _ReviewLine(
                icon: Icons.schedule_outlined,
                label: _scheduledFor == null ? 'When' : 'Scheduled for',
                value: _scheduledFor == null
                    ? 'Now'
                    : _formatDateTime(_scheduledFor!),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(child: Text('Estimated fare')),
                  Text(
                    _formatFare(option.fare),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(sheetContext, true),
                child: Text(
                  _scheduledFor == null ? 'Request ride' : 'Schedule ride',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _booking = true);
    try {
      final order = await EfataApiClient.instance.bookRide(
        quoteId: quote.id,
        rideClass: option.rideClass,
        paymentMethod: _paymentMethod,
        scheduledFor: _scheduledFor,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => TrackDeliveryScreen(orderId: order.id, isRide: true),
        ),
      );
    } on EfataApiException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        'no_ride_drivers_available' =>
          'No eligible drivers are nearby right now. Try a different class or schedule this ride.',
        'ride_quote_expired' =>
          'This fare has expired. Refresh ride options to get a new fare.',
        _ => 'Your ride could not be requested. Please try again.',
      };
      _showMessage(message);
      if (error.code == 'ride_quote_expired') await _loadRouteAndQuote();
    } catch (_) {
      if (mounted)
        _showMessage(
          'Your ride could not be requested. Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _booking = false);
    }
  }

  Future<void> _switchToGoods() async {
    final switchNow = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Switch to Send goods?'),
        content: const Text(
          'Your pickup and destination will be carried over. You can add parcel details in the goods flow.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay here'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Switch'),
          ),
        ],
      ),
    );
    if (switchNow != true || !mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => SimpleOrderForm(
          initialScheduledFor: _scheduledFor,
          initialPickup: _pickup?.label,
          initialPickupLat: _pickup?.latitude,
          initialPickupLng: _pickup?.longitude,
          initialDropoff: _dropoff?.label,
          initialDropoffLat: _dropoff?.latitude,
          initialDropoffLng: _dropoff?.longitude,
        ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;
    final pickup = _pickup;
    final dropoff = _dropoff;
    final options = _quote?.options ?? const <EfataRideOption>[];
    final selected = options.where((option) => option.rideClass == _selectedClass).firstOrNull;
    final mapTarget = pickup == null
        ? const LatLng(9.0765, 7.3986)
        : LatLng(pickup.latitude, pickup.longitude);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        title: Text(widget.scheduleOnOpen ? 'Schedule a ride' : 'Choose a ride'),
        actions: [
          TextButton.icon(
            onPressed: _switchToGoods,
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('Send instead'),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: GoogleMap(
              initialCameraPosition: CameraPosition(target: mapTarget, zoom: pickup == null ? 5.5 : 15),
              onMapCreated: (controller) {
                _mapController = controller;
                if (route != null) unawaited(_fitRoute(route));
                if (pickup != null) {
                  unawaited(controller.animateCamera(CameraUpdate.newLatLngZoom(
                    LatLng(pickup.latitude, pickup.longitude), 15,
                  )));
                }
              },
              onTap: _onMapTap,
              myLocationEnabled: _locationGranted,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              mapToolbarEnabled: false,
              markers: {
                if (pickup != null)
                  Marker(markerId: const MarkerId('pickup'), position: LatLng(pickup.latitude, pickup.longitude), infoWindow: const InfoWindow(title: 'Pickup')),
                if (dropoff != null)
                  Marker(markerId: const MarkerId('dropoff'), position: LatLng(dropoff.latitude, dropoff.longitude), infoWindow: const InfoWindow(title: 'Destination')),
              },
              polylines: {
                if (route != null)
                  Polyline(polylineId: const PolylineId('ride-route'), points: route.points, color: EfataPalette.brandAccent, width: 5),
              },
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + kToolbarHeight + 4,
            left: 14,
            right: 14,
            child: _RideLocationPanel(
              pickup: pickup?.label ?? (_locating ? 'Finding your location…' : 'Choose pickup'),
              destination: dropoff?.label,
              isEditingPickup: _editingPickup,
              controller: _locationSearch,
              suggestions: _suggestions,
              onPickupTap: () => _choosePlace(pickup: true),
              onDestinationTap: () => _choosePlace(pickup: false),
              onSearchChanged: _setSearchText,
              onSuggestionTap: _selectSuggestion,
              onUseCurrentLocation: _initializePickup,
              locating: _locating,
            ),
          ),
          Positioned(
            right: 16,
            top: MediaQuery.of(context).padding.top + kToolbarHeight + 176,
            child: FloatingActionButton.small(
              heroTag: 'ride-center-map',
              onPressed: () {
                final current = _pickup;
                if (current != null && _mapController != null) {
                  unawaited(_mapController!.animateCamera(CameraUpdate.newLatLngZoom(
                    LatLng(current.latitude, current.longitude), 15,
                  )));
                } else {
                  unawaited(_initializePickup());
                }
              },
              child: const Icon(Icons.my_location),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: route == null ? .19 : .40,
            minChildSize: .17,
            maxChildSize: .67,
            builder: (context, scrollController) => Material(
              color: Theme.of(context).colorScheme.surface.withValues(alpha: .96),
              elevation: 10,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              clipBehavior: Clip.antiAlias,
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                children: [
                  Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: Theme.of(context).colorScheme.outlineVariant, borderRadius: BorderRadius.circular(4)))),
                  const SizedBox(height: 12),
                  if (route == null) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('Your pickup is on the map. Search for a destination or tap the map to choose one.', textAlign: TextAlign.center),
                    ),
                    if (_loadingRoute) const LinearProgressIndicator(),
                    if (_routeMessage != null)
                      _MessageCard(message: _routeMessage!, onRetry: _loadRouteAndQuote),
                  ]
                  else ...[
                    Text('${route.distanceKm.toStringAsFixed(1)} km · ${route.durationMinutes} min estimated', style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 12),
                    Text('Choose a ride', style: Theme.of(context).textTheme.titleLarge),
                    if (_loadingRoute) const LinearProgressIndicator(),
                    if (_routeMessage != null)
                      _MessageCard(message: _routeMessage!, onRetry: _loadRouteAndQuote),
                    for (final option in options)
                      _RideOptionCard(
                        option: option,
                        selected: _selectedClass == option.rideClass,
                        canBook: _scheduledFor != null || !option.isBusy,
                        onTap: () => setState(() => _selectedClass = option.rideClass),
                      ),
                    if (_quote != null && options.isEmpty)
                      const _MessageCard(message: 'No configured ride class is available for this location.'),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _choosePayment,
                      borderRadius: EfataCorners.control,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [
                          Icon(_paymentMethod == 'Cash' ? Icons.payments_outlined : Icons.account_balance_outlined, color: EfataPalette.brandAccent),
                          const SizedBox(width: 8),
                          Text(_paymentMethod),
                          const Icon(Icons.keyboard_arrow_down),
                        ]),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _chooseSchedule,
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text(_scheduledFor == null ? 'Schedule · Today' : _formatScheduleLabel(_scheduledFor!)),
                  ),
                  if (_scheduledFor != null)
                    IconButton(tooltip: 'Ride now', onPressed: () => setState(() => _scheduledFor = null), icon: const Icon(Icons.close)),
                ],
              ),
              FilledButton(
                onPressed: selected == null || (selected.isBusy && _scheduledFor == null) || _booking
                    ? null
                    : () => _reviewAndBook(selected),
                child: _booking
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(selected == null ? 'Choose a ride' : _scheduledFor == null ? 'Request ${selected.name}' : 'Schedule ${selected.name}'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatScheduleLabel(DateTime date) {
    final now = DateTime.now();
    final day = date.year == now.year && date.month == now.month && date.day == now.day
        ? 'Today'
        : '${date.day}/${date.month}';
    return '$day · ${TimeOfDay.fromDateTime(date).format(context)}';
  }

  String _formatDateTime(DateTime date) =>
      '${date.day}/${date.month}/${date.year} · ${TimeOfDay.fromDateTime(date).format(context)}';

  String _formatFare(double amount) => '₦${amount.toStringAsFixed(0)}';
}

class _RideLocationPanel extends StatelessWidget {
  const _RideLocationPanel({
    required this.pickup,
    required this.destination,
    required this.isEditingPickup,
    required this.controller,
    required this.suggestions,
    required this.onPickupTap,
    required this.onDestinationTap,
    required this.onSearchChanged,
    required this.onSuggestionTap,
    required this.onUseCurrentLocation,
    required this.locating,
  });

  final String pickup;
  final String? destination;
  final bool isEditingPickup;
  final TextEditingController controller;
  final List<PlaceSuggestion> suggestions;
  final VoidCallback onPickupTap;
  final VoidCallback onDestinationTap;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<PlaceSuggestion> onSuggestionTap;
  final VoidCallback onUseCurrentLocation;
  final bool locating;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surface.withValues(alpha: .96),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const Icon(Icons.my_location, color: EfataPalette.brandAccent),
            const SizedBox(width: 10),
            Expanded(
              child: InkWell(
                onTap: onPickupTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(isEditingPickup ? 'Tap the map or search for pickup' : pickup, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Use my current location',
              onPressed: locating ? null : onUseCurrentLocation,
              icon: locating
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location_outlined),
            ),
          ]),
          const Divider(height: 1),
          Row(children: [
            const Icon(Icons.location_on_outlined, color: EfataPalette.error),
            const SizedBox(width: 10),
            Expanded(
              child: isEditingPickup
                  ? TextField(
                      controller: controller,
                      autofocus: true,
                      decoration: const InputDecoration(hintText: 'Search pickup location', border: InputBorder.none),
                      onChanged: onSearchChanged,
                    )
                  : TextField(
                      controller: controller,
                      decoration: InputDecoration(hintText: destination ?? 'Where to?', border: InputBorder.none),
                      onTap: onDestinationTap,
                      onChanged: onSearchChanged,
                    ),
            ),
            if (destination != null && !isEditingPickup)
              IconButton(tooltip: 'Edit destination', onPressed: onDestinationTap, icon: const Icon(Icons.edit_outlined)),
          ]),
          if (suggestions.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 190),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: suggestions.length,
                itemBuilder: (context, index) {
                  final suggestion = suggestions[index];
                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.place_outlined),
                    title: Text(suggestion.title),
                    subtitle: Text(suggestion.subtitle),
                    onTap: () => onSuggestionTap(suggestion),
                  );
                },
              ),
            ),
        ]),
      ),
    );
  }
}

class _RidePlace {
  const _RidePlace({
    required this.label,
    required this.latitude,
    required this.longitude,
  });
  final String label;
  final double latitude;
  final double longitude;
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({
    required this.pickup,
    required this.dropoff,
    required this.onPickup,
    required this.onDropoff,
  });
  final String? pickup;
  final String? dropoff;
  final VoidCallback onPickup;
  final VoidCallback onDropoff;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(
              Icons.circle_outlined,
              color: EfataPalette.brandAccent,
            ),
            title: Text(pickup ?? 'Choose pickup'),
            subtitle: Text(
              pickup == null
                  ? 'Use your location or select a point on the map'
                  : 'Pickup',
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: onPickup,
          ),
          const Divider(height: 1, indent: 56),
          ListTile(
            leading: const Icon(
              Icons.location_on_outlined,
              color: EfataPalette.error,
            ),
            title: Text(dropoff ?? 'Where to?'),
            subtitle: const Text('Destination'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: onDropoff,
          ),
        ],
      ),
    ),
  );
}

class _RideOptionCard extends StatelessWidget {
  const _RideOptionCard({
    required this.option,
    required this.selected,
    required this.canBook,
    required this.onTap,
  });
  final EfataRideOption option;
  final bool selected;
  final bool canBook;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final border = selected
        ? EfataPalette.brandAccent
        : theme.colorScheme.outlineVariant;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: canBook
          ? theme.colorScheme.surface
          : theme.colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: EfataCorners.card,
        side: BorderSide(color: border, width: selected ? 2 : 1),
      ),
      child: InkWell(
        onTap: canBook ? onTap : null,
        borderRadius: EfataCorners.card,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                option.rideClass == 'executive'
                    ? Icons.directions_car_filled_outlined
                    : Icons.local_taxi_outlined,
                size: 30,
                color: canBook ? EfataPalette.brandAccent : theme.disabledColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      option.isBusy
                          ? 'Busy · no eligible drivers in your state'
                          : '${option.availabilityLabel} · ${option.seats} seats',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '₦${option.fare.toStringAsFixed(0)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: canBook
                      ? theme.colorScheme.onSurface
                      : theme.disabledColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(child: Text(message)),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

class _ReviewLine extends StatelessWidget {
  const _ReviewLine({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19),
        const SizedBox(width: 10),
        SizedBox(width: 100, child: Text(label)),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
