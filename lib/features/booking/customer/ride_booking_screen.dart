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

import '../../../shared/navigation/dashboard_stage.dart';
import '../../tracking/track_delivery_screen.dart';
import 'simple_order_form.dart';
import 'widgets/booking_panel.dart';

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

class _RideBookingScreenState extends State<RideBookingScreen>
    with TickerProviderStateMixin {
  List<(String, String)> get _rideClasses => _dispatchMode
      ? const [('dispatch', 'Dispatch Ride')]
      : const <(String, String)>[
          ('standard', 'Standard ride'),
          ('executive', 'Efata Executive'),
          ('dispatch', 'Dispatch Ride'),
        ];

  late bool _dispatchMode = widget.onlyClass == 'dispatch';

  _RidePlace? _pickup;
  _RidePlace? _dropoff;
  EfataRideQuote? _quote;
  Map<String, EfataRideAvailability> _availability = const {};
  GoogleRouteResult? _route;
  String? _selectedClass;
  String _paymentMethod = 'Cash';
  DateTime? _scheduledFor;
  bool _loadingRoute = false;
  bool _booking = false;
  bool _canRetryRouteOptions = true;
  String? _routeMessage;
  GoogleMapController? _mapController;
  final TextEditingController _locationSearch = TextEditingController();
  Timer? _searchDebounce;
  Timer? _vehiclesTimer;
  bool _refreshingVehicles = false;
  final Map<String, BitmapDescriptor> _vehicleIcons = {};
  Map<String, LatLng> _vehicleFrom = {}, _vehicleTo = {};
  late final AnimationController _vehicleMotion =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))
        ..addListener(() {
          if (mounted) setState(() {});
        });
  LatLng _vehiclePosition(Map<String, dynamic> vehicle) {
    final id = vehicle['id'].toString();
    final target =
        _vehicleTo[id] ??
        LatLng(
          (vehicle['lat'] as num).toDouble(),
          (vehicle['lng'] as num).toDouble(),
        );
    final from = _vehicleFrom[id] ?? target;
    final progress = Curves.easeInOut.transform(_vehicleMotion.value);
    return LatLng(
      from.latitude + (target.latitude - from.latitude) * progress,
      from.longitude + (target.longitude - from.longitude) * progress,
    );
  }

  String _mapVehicleIconKey(Map<String, dynamic> vehicle) {
    final service = _selectedClass ?? (_dispatchMode ? 'dispatch' : 'standard');
    final from = _vehicleFrom[vehicle['id']];
    final to = _vehicleTo[vehicle['id']];
    return from != null && to != null && to.latitude > from.latitude
        ? 'rear/$service'
        : service;
  }

  Future<void> _loadVehicleIcons() async {
    for (final service in [
      'standard',
      'executive',
      'dispatch',
      'rear/standard',
      'rear/executive',
      'rear/dispatch',
    ]) {
      final icon = await BitmapDescriptor.asset(
        const ImageConfiguration(size: Size(44, 44)),
        'assets/vehicles/$service.png',
        width: 44,
        height: 44,
      );
      if (mounted) setState(() => _vehicleIcons[service] = icon);
    }
  }

  List<PlaceSuggestion> _suggestions = [];
  bool _editingPickup = false;
  bool _locationGranted = false;
  bool _locating = false;
  int _routeVersion = 0;
  BookingPanelStop _panel = BookingPanelStop.compact;

  @override
  void initState() {
    super.initState();
    _scheduledFor = widget.scheduledFor;
    unawaited(_loadVehicleIcons());
    _vehiclesTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshVehicles(),
    );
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
    _vehiclesTimer?.cancel();
    _vehicleMotion.dispose();
    _locationSearch.dispose();
    super.dispose();
  }

  Future<void> _refreshVehicles() async {
    final pickup = _pickup;
    if (pickup == null || _refreshingVehicles || _booking) return;
    _refreshingVehicles = true;
    final classes = _rideClasses;
    try {
      final results = await Future.wait(
        classes.map(
          (entry) => EfataApiClient.instance.rideAvailability(
            pickupLat: pickup.latitude,
            pickupLng: pickup.longitude,
            rideClass: entry.$1,
          ),
        ),
      );
      if (mounted &&
          identical(pickup, _pickup) &&
          classes.length == _rideClasses.length) {
        final old = {
          for (final availability in _availability.values)
            for (final vehicle in availability.vehicles)
              vehicle['id'].toString(): _vehiclePosition(vehicle),
        };
        _vehicleFrom = old;
        _vehicleTo = {
          for (final availability in results)
            for (final vehicle in availability.vehicles)
              vehicle['id'].toString(): LatLng(
                (vehicle['lat'] as num).toDouble(),
                (vehicle['lng'] as num).toDouble(),
              ),
        };
        _vehicleMotion.forward(from: 0);
        setState(() {
          _availability = {
            for (var i = 0; i < results.length; i++) classes[i].$1: results[i],
          };
          final quote = _quote;
          if (quote != null)
            _quote = EfataRideQuote(
              id: quote.id,
              distanceMeters: quote.distanceMeters,
              durationSeconds: quote.durationSeconds,
              options: quote.options
                  .map(
                    (option) => option.copyWith(
                      nearbyDrivers:
                          _availability[option.rideClass]?.driverCount ?? 0,
                      search: _availability[option.rideClass]?.search ?? 'none',
                      searchRadiusKm: _availability[option.rideClass]?.radiusKm,
                    ),
                  )
                  .toList(),
            );
        });
      }
    } catch (_) {
      /* Keep the last successful observation during transient errors. */
    } finally {
      _refreshingVehicles = false;
    }
  }

  Future<void> _initializePickup() async {
    final original = _pickup;
    setState(() => _locating = true);
    final access = await LocationService.requestLocationAccess().catchError(
      (_) => LocationAccessStatus.unavailable,
    );
    if (!mounted) return;
    if (access != LocationAccessStatus.granted) {
      setState(() => _locating = false);
      return;
    }
    setState(() => _locationGranted = true);
    final position = await LocationService.getCurrentPosition().catchError(
      (_) => null,
    );
    if (!mounted) return;
    if (position == null ||
        _pickup != original ||
        (original == null &&
            _editingPickup &&
            _locationSearch.text.isNotEmpty)) {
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
      _editingPickup = false;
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
      setState(
        () => _suggestions = PlaceSuggestionService.suggestionsFor(query),
      );
    });
  }

  Future<void> _selectSuggestion(PlaceSuggestion suggestion) async {
    final place = _RidePlace(
      label: suggestion.address,
      latitude: suggestion.latitude,
      longitude: suggestion.longitude,
    );
    _searchDebounce?.cancel();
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
    if (_pickup != null && _dropoff != null) {
      await _loadRouteAndQuote();
    } else {
      await _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(place.latitude, place.longitude), 15),
      );
    }
  }

  Future<void> _onMapTap(LatLng point) async {
    FocusScope.of(context).unfocus();
    _searchDebounce?.cancel();
    final selectingPickup = _editingPickup || _pickup == null;
    final place = _RidePlace(
      label: selectingPickup
          ? 'Selected pickup location'
          : 'Selected destination',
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
    _searchDebounce?.cancel();
    setState(() {
      _editingPickup = pickup;
      _locationSearch.clear();
      _suggestions = [];
    });
  }

  Future<void> _loadRouteAndQuote() async {
    final pickup = _pickup;
    final dropoff = _dropoff;
    if (pickup == null || dropoff == null) return;
    final version = ++_routeVersion;
    setState(() {
      if (_panel == BookingPanelStop.compact) _panel = BookingPanelStop.review;
      _loadingRoute = true;
      _routeMessage = null;
      _canRetryRouteOptions = true;
      _quote = null;
      _availability = const {};
    });
    try {
      if (pickup.latitude == dropoff.latitude &&
          pickup.longitude == dropoff.longitude) {
        setState(() => _routeMessage = 'Choose a different destination.');
        return;
      }
      final route = await GoogleRouteService.routeBetween(
        pickup: LatLng(pickup.latitude, pickup.longitude),
        dropoff: LatLng(dropoff.latitude, dropoff.longitude),
      );
      if (route == null) {
        if (!mounted || version != _routeVersion) return;
        setState(
          () => _routeMessage =
              'Route preview is unavailable. Try again when the map service is available.',
        );
        return;
      }
      if (!mounted || version != _routeVersion) return;
      setState(() => _route = route);
      unawaited(_fitRoute(route));
      final availabilityResults = await Future.wait(
        _rideClasses
            .map((entry) => entry.$1)
            .map(
              (rideClass) => EfataApiClient.instance.rideAvailability(
                pickupLat: pickup.latitude,
                pickupLng: pickup.longitude,
                rideClass: rideClass,
              ),
            ),
      );
      final availabilityByClass = <String, EfataRideAvailability>{
        for (var i = 0; i < availabilityResults.length; i++)
          _rideClasses[i].$1: availabilityResults[i],
      };
      if (mounted && version == _routeVersion) {
        setState(() => _availability = availabilityByClass);
      }
      final quote = await EfataApiClient.instance.quoteRide(
        pickup: pickup.label,
        pickupLat: pickup.latitude,
        pickupLng: pickup.longitude,
        dropoff: dropoff.label,
        dropoffLat: dropoff.latitude,
        dropoffLng: dropoff.longitude,
      );
      if (!mounted || version != _routeVersion) return;
      final optionsWithAvailability = _rideClasses.map((entry) {
        final availability = availabilityByClass[entry.$1];
        final option =
            quote.options
                .where((option) => option.rideClass == entry.$1)
                .firstOrNull ??
            EfataRideOption(
              rideClass: entry.$1,
              name: entry.$2,
              fare: 0,
              nearbyDrivers: availability?.driverCount ?? 0,
              seats: entry.$1 == 'dispatch' ? 0 : 4,
            );
        return option.copyWith(
          nearbyDrivers: availability?.driverCount ?? 0,
          search: availability?.search ?? 'none',
          searchRadiusKm: availability?.radiusKm,
        );
      }).toList();
      final usableOptions = optionsWithAvailability;
      setState(() {
        _route = route;
        _quote = EfataRideQuote(
          id: quote.id,
          distanceMeters: quote.distanceMeters,
          durationSeconds: quote.durationSeconds,
          options: List<EfataRideOption>.unmodifiable(usableOptions),
        );
        _selectedClass =
            usableOptions
                .where(
                  (option) =>
                      option.rideClass == widget.onlyClass &&
                      !option.isBusy &&
                      option.fare > 0,
                )
                .firstOrNull
                ?.rideClass ??
            usableOptions
                .where((option) => !option.isBusy && option.fare > 0)
                .firstOrNull
                ?.rideClass;
      });
      unawaited(_fitRoute(route));
    } on EfataApiException catch (error) {
      if (!mounted || version != _routeVersion) return;
      final message = error.statusCode == 404
          ? 'Ride pricing and booking are not available on the server yet.'
          : switch (error.code) {
              'ride_pricing_unavailable' =>
                'Ride fares are not configured yet. Efata staff need to publish fares first.',
              'ride_routing_unavailable' =>
                'The route service is unavailable right now. Try again shortly.',
              'no_ride_classes_available' =>
                'No ride classes are available in this area yet.',
              _ =>
                'Ride options could not load. Check your connection and try again.',
            };
      _keepAvailabilityVisible(
        message,
        canRetry:
            error.statusCode != 404 && error.code != 'ride_pricing_unavailable',
      );
    } catch (_) {
      if (!mounted || version != _routeVersion) return;
      _keepAvailabilityVisible(
        'Ride fares are temporarily unavailable. You can still check which ride classes have online drivers.',
      );
    } finally {
      if (mounted && version == _routeVersion) {
        setState(() => _loadingRoute = false);
      }
    }
  }

  void _keepAvailabilityVisible(String message, {bool canRetry = true}) {
    final availability = _availability;
    final fallbackOptions = _rideClasses
        .map((entry) {
          final result = availability[entry.$1];
          return EfataRideOption(
            rideClass: entry.$1,
            name: entry.$2,
            fare: 0,
            nearbyDrivers: result?.driverCount ?? 0,
            seats: 4,
            search: result?.search ?? 'none',
            searchRadiusKm: result?.radiusKm,
          );
        })
        .toList(growable: false);
    setState(() {
      _routeMessage = message;
      _canRetryRouteOptions = canRetry;
      if (availability.isNotEmpty) {
        _quote = EfataRideQuote(
          id: '',
          distanceMeters: ((_route?.distanceKm ?? 0) * 1000).round(),
          durationSeconds: ((_route?.durationMinutes ?? 0) * 60).round(),
          options: fallbackOptions,
        );
        _selectedClass ??= fallbackOptions
            .where((option) => !option.isBusy && option.fare > 0)
            .firstOrNull
            ?.rideClass;
      }
    });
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
    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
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
    if (quote == null || (option.isBusy && _scheduledFor == null) || _booking)
      return;
    await _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(
        LatLng(_pickup!.latitude, _pickup!.longitude),
        16,
      ),
    );
    if (!mounted) return;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      barrierColor: Colors.transparent,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 450),
        reverseDuration: Duration(milliseconds: 280),
      ),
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
                    ? 'Confirm pickup spot'
                    : 'Review scheduled ride',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text('Check the pickup pin on the map before requesting.'),
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext, false);
                  setState(() {
                    _editingPickup = true;
                  });
                },
                icon: const Icon(Icons.edit_location_alt_outlined),
                label: const Text('Change pickup'),
              ),
              const SizedBox(height: 8),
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
                  _scheduledFor == null
                      ? 'Confirm order'
                      : 'Confirm scheduled order',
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
      DashboardStage.show(
        context,
        TrackDeliveryScreen(
          orderId: order.id,
          isRide: option.rideClass != 'dispatch',
        ),
        replace: true,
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
          if (_dispatchMode && widget.onlyClass != 'dispatch')
            IconButton(
              tooltip: 'Back to ride options',
              icon: const Icon(Icons.local_taxi_outlined),
              onPressed: () {
                setState(() {
                  _dispatchMode = false;
                  _selectedClass = null;
                });
                unawaited(_refreshVehicles());
              },
            ),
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
    DashboardStage.show(
      context,
      SimpleOrderForm(
        initialScheduledFor: _scheduledFor,
        initialPickup: _pickup?.label,
        initialPickupLat: _pickup?.latitude,
        initialPickupLng: _pickup?.longitude,
        initialDropoff: _dropoff?.label,
        initialDropoffLat: _dropoff?.latitude,
        initialDropoffLng: _dropoff?.longitude,
      ),
      replace: true,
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
    final options = (_quote?.options ?? const <EfataRideOption>[])
        .where((option) => !_dispatchMode || option.rideClass == 'dispatch')
        .toList();
    final fareAvailable = _quote?.id.isNotEmpty == true;
    final selected = options
        .where((option) => option.rideClass == _selectedClass)
        .firstOrNull;
    final mapTarget = pickup == null
        ? const LatLng(9.0765, 7.3986)
        : LatLng(pickup.latitude, pickup.longitude);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showPanel = !keyboard && _suggestions.isEmpty;
    final canRequest =
        selected != null &&
        !selected.isBusy &&
        selected.fare > 0 &&
        fareAvailable;
    final hasPoints = pickup != null && dropoff != null;
    return MapWorkspace(
      title: Text(
        widget.onlyClass == 'executive'
            ? 'Efata Executive'
            : widget.scheduleOnOpen
            ? 'Schedule a ride'
            : _dispatchMode
            ? 'Dispatch Ride'
            : 'Choose a ride',
      ),
      actions: [
        if (_dispatchMode && widget.onlyClass != 'dispatch')
          IconButton(
            tooltip: 'Back to ride options',
            icon: const Icon(Icons.local_taxi_outlined),
            onPressed: () {
              setState(() {
                _dispatchMode = false;
                _selectedClass = null;
              });
              unawaited(_refreshVehicles());
            },
          ),
        IconButton(
          onPressed: _switchToGoods,
          icon: const Icon(Icons.inventory_2_outlined),
          tooltip: 'Send instead',
        ),
      ],
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) => DashboardMapLayer(
                map: GoogleMap(
                  padding: showPanel
                      ? EdgeInsets.only(
                          top: (box.maxHeight * .32).clamp(0.0, 190.0),
                          bottom: _panel.mapInset(box.maxHeight),
                        )
                      : EdgeInsets.zero,
                  initialCameraPosition: CameraPosition(
                    target: mapTarget,
                    zoom: pickup == null ? 5.5 : 15,
                  ),
                  onMapCreated: (controller) {
                    _mapController = controller;
                    if (route != null) {
                      unawaited(_fitRoute(route));
                    } else if (pickup != null) {
                      unawaited(
                        controller.animateCamera(
                          CameraUpdate.newLatLngZoom(
                            LatLng(pickup.latitude, pickup.longitude),
                            15,
                          ),
                        ),
                      );
                    }
                  },
                  onTap: _onMapTap,
                  myLocationEnabled: _locationGranted,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  mapToolbarEnabled: false,
                  markers: {
                    for (final vehicle
                        in (_availability[_selectedClass ??
                                    (_dispatchMode ? 'dispatch' : 'standard')]
                                ?.vehicles ??
                            const <Map<String, dynamic>>[]))
                      if (vehicle['lat'] is num && vehicle['lng'] is num)
                        Marker(
                          markerId: MarkerId('available-${vehicle['id']}'),
                          position: _vehiclePosition(vehicle),
                          flat: true,
                          rotation:
                              _mapVehicleIconKey(vehicle).startsWith('rear/') ||
                                  (_selectedClass ?? widget.onlyClass) ==
                                      'dispatch'
                              ? 0
                              : 180,
                          anchor: const Offset(.5, .5),
                          icon:
                              _vehicleIcons[_mapVehicleIconKey(vehicle)] ??
                              BitmapDescriptor.defaultMarkerWithHue(
                                BitmapDescriptor.hueCyan,
                              ),
                          infoWindow: InfoWindow(
                            title: _dispatchMode
                                ? 'Available dispatch rider'
                                : 'Available driver',
                          ),
                        ),
                    if (pickup != null)
                      Marker(
                        markerId: const MarkerId('pickup'),
                        position: LatLng(pickup.latitude, pickup.longitude),
                        infoWindow: const InfoWindow(title: 'Pickup'),
                      ),
                    if (dropoff != null)
                      Marker(
                        markerId: const MarkerId('dropoff'),
                        position: LatLng(dropoff.latitude, dropoff.longitude),
                        infoWindow: const InfoWindow(title: 'Destination'),
                      ),
                  },
                  polylines: {
                    if (route != null)
                      Polyline(
                        polylineId: const PolylineId('ride-route'),
                        points: route.points,
                        color: EfataPalette.brandAccent,
                        width: 5,
                      ),
                  },
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            bottom: 0,
            left: 14,
            right: 14,
            child: Align(
              alignment: Alignment.topCenter,
              child: DashboardMotion(
                edge: AxisDirection.up,
                child: SingleChildScrollView(
                  primary: false,
                  child: _RideLocationPanel(
                    pickup:
                        pickup?.label ??
                        (_locating
                            ? 'Finding your location…'
                            : 'Choose pickup'),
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
              ),
            ),
          ),
          if (showPanel)
            Positioned(
              right: 16,
              top: 154,
              child: DashboardMotion(
                edge: AxisDirection.right,
                child: FloatingActionButton.small(
                  heroTag: 'ride-center-map',
                  onPressed: () {
                    final current = _pickup;
                    if (current != null && _mapController != null) {
                      unawaited(
                        _mapController!.animateCamera(
                          CameraUpdate.newLatLngZoom(
                            LatLng(current.latitude, current.longitude),
                            15,
                          ),
                        ),
                      );
                    } else {
                      unawaited(_initializePickup());
                    }
                  },
                  child: const Icon(Icons.my_location),
                ),
              ),
            ),
          if (showPanel)
            Positioned.fill(
              child: DashboardMotion(
                edge: AxisDirection.down,
                child: BookingPanel(
                  stop: _panel,
                  onSettled: (stop) => setState(() => _panel = stop),
                  title:
                      selected?.name ??
                      (_loadingRoute
                          ? 'Checking fares…'
                          : hasPoints
                          ? 'Ride options'
                          : 'Plan your ride'),
                  amount:
                      selected == null || !fareAvailable || selected.fare <= 0
                      ? null
                      : _formatFare(selected.fare),
                  action: hasPoints
                      ? FilledButton(
                          onPressed: canRequest && !_booking
                              ? () => _reviewAndBook(selected)
                              : null,
                          child: _booking
                              ? const SizedBox.square(
                                  dimension: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  (!fareAvailable ||
                                          (selected != null &&
                                              selected.fare <= 0))
                                      ? 'Fare estimate unavailable'
                                      : selected == null || selected.isBusy
                                      ? 'No rides available in your state'
                                      : _scheduledFor == null
                                      ? 'Request ${selected.name}'
                                      : 'Schedule ${selected.name}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        )
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!hasPoints)
                        const Text(
                          'Search above or tap the map to choose a point.',
                        ),
                      if (route != null)
                        Text(
                          '${route.distanceKm.toStringAsFixed(1)} km · ${route.durationMinutes} min estimated',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      if (_loadingRoute) const LinearProgressIndicator(),
                      if (_routeMessage != null)
                        _MessageCard(
                          message: _routeMessage!,
                          onRetry: _canRetryRouteOptions
                              ? _loadRouteAndQuote
                              : null,
                        ),
                      const SizedBox(height: 12),
                      for (final option in options)
                        RideOptionCard(
                          option: option,
                          selected: _selectedClass == option.rideClass,
                          canBook: !option.isBusy,
                          fareAvailable: fareAvailable && option.fare > 0,
                          onTap: () => setState(() {
                            _selectedClass = option.rideClass;
                            if (option.rideClass == 'dispatch') {
                              _dispatchMode = true;
                              _loadingRoute = false;
                              _routeVersion++;
                            }
                          }),
                        ),
                      if (_quote != null && options.isEmpty)
                        const _MessageCard(
                          message:
                              'No configured ride class is available for this location.',
                        ),

                      const Divider(height: 20),
                      _bookingPreferences(),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bookingPreferences() => Wrap(
    spacing: 8,
    runSpacing: 4,
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      TextButton.icon(
        onPressed: _choosePayment,
        icon: Icon(
          _paymentMethod == 'Cash'
              ? Icons.payments_outlined
              : Icons.account_balance_outlined,
        ),
        label: Text(_paymentMethod),
      ),
      OutlinedButton.icon(
        onPressed: _chooseSchedule,
        icon: const Icon(Icons.calendar_month_outlined),
        label: Text(
          _scheduledFor == null
              ? 'Schedule · Today'
              : _formatScheduleLabel(_scheduledFor!),
        ),
      ),
      if (_scheduledFor != null)
        IconButton(
          tooltip: 'Ride now',
          onPressed: () => setState(() => _scheduledFor = null),
          icon: const Icon(Icons.close),
        ),
    ],
  );

  String _formatScheduleLabel(DateTime date) {
    final now = DateTime.now();
    final day =
        date.year == now.year && date.month == now.month && date.day == now.day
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.my_location, color: EfataPalette.brandAccent),
                const SizedBox(width: 10),
                Expanded(
                  child: isEditingPickup
                      ? TextField(
                          controller: controller,
                          autofocus: true,
                          decoration: const InputDecoration(
                            hintText: 'Search pickup',
                            border: InputBorder.none,
                          ),
                          onChanged: onSearchChanged,
                        )
                      : InkWell(
                          onTap: onPickupTap,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              pickup,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                ),
                if (isEditingPickup)
                  IconButton(
                    tooltip: 'Search destination',
                    icon: const Icon(Icons.close),
                    onPressed: onDestinationTap,
                  ),
                IconButton(
                  tooltip: 'Use my current location',
                  onPressed: locating ? null : onUseCurrentLocation,
                  icon: locating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_outlined),
                ),
              ],
            ),
            const Divider(height: 1),
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  color: EfataPalette.error,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: isEditingPickup
                      ? InkWell(
                          onTap: onDestinationTap,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              destination ?? 'Where to?',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                      : TextField(
                          controller: controller,
                          decoration: InputDecoration(
                            hintText: destination ?? 'Where to?',
                            border: InputBorder.none,
                          ),
                          onChanged: onSearchChanged,
                        ),
                ),
                if (destination != null && !isEditingPickup)
                  IconButton(
                    tooltip: 'Edit destination',
                    onPressed: onDestinationTap,
                    icon: const Icon(Icons.edit_outlined),
                  ),
              ],
            ),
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
          ],
        ),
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

class RideOptionCard extends StatelessWidget {
  const RideOptionCard({
    required this.option,
    required this.selected,
    required this.canBook,
    required this.fareAvailable,
    required this.onTap,
  });
  final EfataRideOption option;
  final bool selected;
  final bool canBook;
  final bool fareAvailable;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final border = selected ? EfataPalette.brandAccent : Colors.transparent;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: border, width: 2),
      ),
      child: InkWell(
        onTap: canBook || option.rideClass == 'dispatch' ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Image.asset(
                'assets/vehicles/${option.rideClass}.png',
                width: 76,
                height: 64,
                fit: BoxFit.contain,
                cacheWidth: 256,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (option.pickupSeconds != null && !option.isBusy)
                      Text(
                        'Pickup ~${(option.pickupSeconds! / 60).ceil()} min',
                        style: theme.textTheme.bodySmall,
                      ),
                    if (option.discountPercent > 0)
                      Text(
                        '${option.discountPercent}% off · promo applied',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: EfataPalette.brandAccent,
                        ),
                      ),
                    if (option.originalFare != null &&
                        option.originalFare! > option.fare)
                      Text(
                        '₦${option.originalFare!.toStringAsFixed(0)}',
                        style: const TextStyle(
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    Text(
                      option.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      option.isBusy
                          ? 'No drivers online after searching your state'
                          : option.rideClass == 'dispatch'
                          ? option.availabilityLabel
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
                fareAvailable
                    ? '₦${option.fare.toStringAsFixed(0)}'
                    : 'Fare pending',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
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
