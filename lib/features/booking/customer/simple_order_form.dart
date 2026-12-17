import '../../../shared/widgets/service_vehicle_preview.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:logistics_app/shared/navigation/dashboard_stage.dart';
import '../../../core/models/efata_api_models.dart';
import '../../../shared/widgets/vehicle_illustration.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:logistics_app/core/services/app_notification_banner_service.dart';
import 'package:logistics_app/core/services/efata_api_client.dart';
import 'package:logistics_app/core/services/efata_session.dart';
import 'package:logistics_app/core/services/location_service.dart';
import 'package:logistics_app/core/services/place_suggestion_service.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../core/services/google_route_service.dart';
import '../../transport/transport_directions_screen.dart'
    show transportDirectionsBounds;
import 'widgets/booking_panel.dart';
import 'widgets/bus_hire_request.dart';
import 'package:logistics_app/features/tracking/track_delivery_screen.dart';

class SimpleOrderForm extends StatefulWidget {
  const SimpleOrderForm({
    super.key,
    this.embedded = false,
    this.scheduleOnOpen = false,
    this.initialScheduledFor,
    this.dispatchRide = false,
    this.busHire = false,
    this.previousOrder,
    this.initialPickup,
    this.initialPickupLat,
    this.initialPickupLng,
    this.initialDropoff,
    this.initialDropoffLat,
    this.initialDropoffLng,
  });

  final bool embedded;
  final bool scheduleOnOpen;
  final DateTime? initialScheduledFor;
  final bool dispatchRide;
  final bool busHire;
  final EfataOrder? previousOrder;
  final String? initialPickup;
  final double? initialPickupLat;
  final double? initialPickupLng;
  final String? initialDropoff;
  final double? initialDropoffLat;
  final double? initialDropoffLng;

  @override
  State<SimpleOrderForm> createState() => _SimpleOrderFormState();
}

class _SimpleOrderFormState extends State<SimpleOrderForm> {
  final TextEditingController pickupController = TextEditingController();
  final TextEditingController dropoffController = TextEditingController();
  final TextEditingController itemController = TextEditingController();

  Timer? pickupDebounce;
  Timer? dropoffDebounce;

  List<PlaceSuggestion> pickupSuggestions = [];
  List<PlaceSuggestion> dropoffSuggestions = [];
  List<PlaceSuggestion> recentPickupSuggestions = [];
  List<PlaceSuggestion> recentDropoffSuggestions = [];

  String activeSearch = 'dropoff';
  String vehicleType = 'Truck';
  String paymentMethod = 'Cash on Delivery';
  String scheduleLabel = 'Pickup now';
  DateTime? scheduledPickupAt;

  bool isTypingLocation = false;
  bool isLocatingCurrent = false;
  bool isSubmitting = false;
  Uint8List? _parcelPhoto;

  bool get _dispatch =>
      widget.dispatchRide || widget.previousOrder?.vehicleType == 'Motorbike';
  bool _moving = false;
  final _access = TextEditingController();
  String _load = 'A few items';
  bool _helpers = false;
  bool _choosingPoint = false;
  int _locationRevision = 0;
  GoogleMapController? _map;
  GoogleRouteResult? _route;
  bool _routeUnavailable = false;
  int _version = 0;
  BookingPanelStop _panel = BookingPanelStop.review;

  LatLng? get _from => pickupLat == null || pickupLng == null
      ? null
      : LatLng(pickupLat!, pickupLng!);
  LatLng? get _to => dropoffLat == null || dropoffLng == null
      ? null
      : LatLng(dropoffLat!, dropoffLng!);

  String get _description => !_moving
      ? itemController.text.trim()
      : [
          'Home move • $_load',
          itemController.text.trim(),
          if (_access.text.trim().isNotEmpty) 'Access: ${_access.text.trim()}',
          'Loading help requested: ${_helpers ? "yes" : "no"}',
        ].join('\n');

  void _fit() {
    final from = _from, to = _to;
    final point = from ?? to;
    if (point == null || _map == null) return;
    final points =
        _route?.points ?? [if (from != null) from, if (to != null) to];
    if (points.length < 2 || from == to) {
      _map!.animateCamera(CameraUpdate.newLatLngZoom(point, 15));
      return;
    }
    final bounds = transportDirectionsBounds(points);
    if (bounds != null)
      _map!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 34));
  }

  Future<void> _updateRoute(int version, LatLng from, LatLng to) async {
    GoogleRouteResult? result;
    try {
      result = await GoogleRouteService.routeBetween(pickup: from, dropoff: to);
    } catch (_) {
      // Keep both pins and the user's entries when routing is unavailable.
    }
    if (!mounted || version != _version) return;
    setState(() {
      _route = result;
      _routeUnavailable = result == null;
    });
    _fit();
  }

  void _mapTap(LatLng point) {
    if (isSubmitting) return;
    final label =
        'Map pin (${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)})';
    selectSuggestion(
      PlaceSuggestion(
        title: label,
        subtitle: '',
        address: label,
        latitude: point.latitude,
        longitude: point.longitude,
      ),
      isPickup: activeSearch == 'pickup',
    );
  }

  Future<void> _busSchedule() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Bus pickup date',
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
      helpText: 'Bus pickup time',
    );
    if (time == null || !mounted) return;
    final date = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (!date.isAfter(DateTime.now())) {
      AppNotificationBannerService.error('Choose a pickup time in the future.');
      return;
    }
    setState(() {
      scheduledPickupAt = date;
      scheduleLabel =
          '${MaterialLocalizations.of(context).formatMediumDate(date)} · ${time.format(context)}';
    });
  }

  void _pickOnMap() {
    FocusScope.of(context).unfocus();
    setState(() {
      isTypingLocation = false;
      _choosingPoint = true;
      _panel = BookingPanelStop.compact;
    });
  }

  Future<void> _chooseParcelPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 65,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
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
          ].asMap().entries.every((part) => bytes[part.key] == part.value);
      if (bytes.length > 256 * 1024 || !(jpeg || png)) {
        AppNotificationBannerService.error(
          'Choose a smaller JPEG or PNG photo.',
        );
        return;
      }
      if (!isSubmitting) setState(() => _parcelPhoto = bytes);
    } catch (_) {
      if (mounted) {
        AppNotificationBannerService.error('Could not open the photo.');
      }
    }
  }

  double? pickupLat;
  double? pickupLng;
  double? dropoffLat;
  double? dropoffLng;

  double distanceKm = 0;
  double estimatedPrice = 0;

  @override
  void initState() {
    super.initState();
    if (_dispatch) vehicleType = 'Motorbike';
    final previous = widget.previousOrder;
    if (widget.initialScheduledFor case final DateTime scheduled) {
      scheduledPickupAt = scheduled;
      scheduleLabel =
          '${_scheduledDayLabel(scheduled)}, ${_scheduledTimeLabel(TimeOfDay.fromDateTime(scheduled))}';
    }
    if (previous != null) {
      pickupController.text = previous.pickup;
      dropoffController.text = previous.dropoff;
      itemController.text = previous.item;
      pickupLat = previous.pickupLat;
      pickupLng = previous.pickupLng;
      dropoffLat = previous.dropoffLat;
      dropoffLng = previous.dropoffLng;
      if (efataVehicleTypes.contains(previous.vehicleType)) {
        vehicleType = previous.vehicleType;
      }
      calculateDistanceAndPrice();
    } else {
      pickupController.text = widget.initialPickup ?? '';
      dropoffController.text = widget.initialDropoff ?? '';
      pickupLat = widget.initialPickupLat;
      pickupLng = widget.initialPickupLng;
      dropoffLat = widget.initialDropoffLat;
      dropoffLng = widget.initialDropoffLng;
      if (pickupLat != null &&
          pickupLng != null &&
          dropoffLat != null &&
          dropoffLng != null) {
        calculateDistanceAndPrice();
      }
    }
    loadRecentPlaces();
    if (pickupLat == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && pickupLat == null)
          unawaited(useCurrentLocation(isPickup: true, automatic: true));
      });
    }
    if (widget.scheduleOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(openSchedulePicker());
      });
    }
  }

  Future<void> loadRecentPlaces() async {
    final currentUser = EfataSession.instance.accountUid;
    if (currentUser == null) return;

    try {
      final orders = await EfataApiClient.instance.listAllOrders(maxPages: 4);
      final pickupSeen = <String>{};
      final dropoffSeen = <String>{};
      final pickups = <PlaceSuggestion>[];
      final dropoffs = <PlaceSuggestion>[];
      for (final order in orders) {
        _addRecentPlace(
          target: pickups,
          seen: pickupSeen,
          address: order.pickup,
          latitude: order.pickupLat,
          longitude: order.pickupLng,
        );
        _addRecentPlace(
          target: dropoffs,
          seen: dropoffSeen,
          address: order.dropoff,
          latitude: order.dropoffLat,
          longitude: order.dropoffLng,
        );
      }
      if (!mounted) return;
      setState(() {
        recentPickupSuggestions = pickups.take(6).toList();
        recentDropoffSuggestions = dropoffs.take(6).toList();
      });
      return;
    } catch (_) {
      // Saved places are a convenience feature; booking still works with map pick.
    }
  }

  void _addRecentPlace({
    required List<PlaceSuggestion> target,
    required Set<String> seen,
    required dynamic address,
    required dynamic latitude,
    required dynamic longitude,
  }) {
    final cleanAddress = address?.toString().trim() ?? '';
    final lat = latitude is num ? latitude.toDouble() : null;
    final lng = longitude is num ? longitude.toDouble() : null;
    final key = cleanAddress.toLowerCase();

    if (cleanAddress.isEmpty ||
        lat == null ||
        lng == null ||
        seen.contains(key)) {
      return;
    }

    seen.add(key);
    target.add(
      PlaceSuggestion(
        title: PlaceSuggestionService.primaryPlaceName(cleanAddress),
        subtitle: 'Used before',
        address: cleanAddress,
        latitude: lat,
        longitude: lng,
        isRecent: true,
      ),
    );
  }

  List<PlaceSuggestion> _suggestionsFor(
    String query, {
    required bool isPickup,
  }) {
    final recent = isPickup
        ? recentPickupSuggestions
        : recentDropoffSuggestions;
    return PlaceSuggestionService.suggestionsFor(query, recent: recent);
  }

  void onLocationTyped(String value, {required bool isPickup}) {
    if (isPickup) _locationRevision++;
    _choosingPoint = false;
    final debounce = isPickup ? pickupDebounce : dropoffDebounce;
    debounce?.cancel();

    setState(() {
      activeSearch = isPickup ? 'pickup' : 'dropoff';
      isTypingLocation = true;
      if (isPickup) {
        pickupLat = null;
        pickupLng = null;
        pickupSuggestions = isTypingLocation
            ? _suggestionsFor(value, isPickup: true)
            : [];
      } else {
        dropoffLat = null;
        dropoffLng = null;
        dropoffSuggestions = isTypingLocation
            ? _suggestionsFor(value, isPickup: false)
            : [];
      }
      calculateDistanceAndPrice();
    });
  }

  void selectSuggestion(PlaceSuggestion suggestion, {required bool isPickup}) {
    if (isPickup) _locationRevision++;
    setState(() {
      _choosingPoint = false;
      activeSearch = isPickup
          ? 'dropoff'
          : (pickupLat == null ? 'pickup' : 'dropoff');
      if (isPickup) {
        pickupController.text = suggestion.address;
        pickupLat = suggestion.latitude;
        pickupLng = suggestion.longitude;
        pickupSuggestions = [];
      } else {
        dropoffController.text = suggestion.address;
        dropoffLat = suggestion.latitude;
        dropoffLng = suggestion.longitude;
        dropoffSuggestions = [];
      }

      isTypingLocation = false;
      calculateDistanceAndPrice();
      FocusScope.of(context).unfocus();
    });
  }

  Future<void> useCurrentLocation({
    required bool isPickup,
    bool automatic = false,
  }) async {
    final revision = ++_locationRevision;
    setState(() => isLocatingCurrent = true);
    final access = await LocationService.requestLocationAccess().catchError(
      (_) => LocationAccessStatus.unavailable,
    );

    if (!mounted) return;
    if (access != LocationAccessStatus.granted) {
      setState(() => isLocatingCurrent = false);
      if (automatic) {
        if (pickupLat == null && !isTypingLocation)
          setState(() => activeSearch = 'pickup');
        return;
      }
      AppNotificationBannerService.error(
        _locationAccessMessage(access),
        title: 'Location unavailable',
      );
      return;
    }

    try {
      final position = await LocationService.getCurrentPosition();
      if (position == null) {
        throw Exception('Current location is unavailable right now.');
      }

      final label =
          'Current location (${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)})';

      if (!mounted || revision != _locationRevision) return;
      if (automatic && pickupLat != null) return;
      if (automatic && isTypingLocation) {
        if (activeSearch == 'pickup') return;
        setState(() {
          pickupController.text = label;
          pickupLat = position.latitude;
          pickupLng = position.longitude;
          calculateDistanceAndPrice();
        });
      } else {
        selectSuggestion(
          PlaceSuggestion(
            title: label,
            subtitle: '',
            address: label,
            latitude: position.latitude,
            longitude: position.longitude,
          ),
          isPickup: isPickup,
        );
      }
    } catch (_) {
      if (!mounted) return;
      if (automatic && pickupLat == null)
        setState(() => activeSearch = 'pickup');
      if (!automatic)
        AppNotificationBannerService.error(
          'Current location unavailable. Search or tap the map.',
        );
    } finally {
      if (mounted) setState(() => isLocatingCurrent = false);
    }
  }

  String _locationAccessMessage(LocationAccessStatus status) {
    switch (status) {
      case LocationAccessStatus.serviceDisabled:
        return 'Turn on location services to use your current position.';
      case LocationAccessStatus.denied:
        return 'Location permission was denied.';
      case LocationAccessStatus.deniedForever:
        return 'Location permission is permanently denied. Enable it in app settings.';
      case LocationAccessStatus.unavailable:
        return 'Location is unavailable on this device.';
      case LocationAccessStatus.granted:
        return 'Location access granted.';
    }
  }

  void calculateDistanceAndPrice() {
    if (_from != null && _to != null && _panel == BookingPanelStop.compact) {
      _panel = BookingPanelStop.review;
    }
    final version = ++_version;
    _route = null;
    _routeUnavailable = false;
    _fit();
    if (_from != null && _to != null)
      unawaited(_updateRoute(version, _from!, _to!));
    if (!widget.busHire &&
        pickupLat != null &&
        pickupLng != null &&
        dropoffLat != null &&
        dropoffLng != null) {
      final km =
          Geolocator.distanceBetween(
            pickupLat!,
            pickupLng!,
            dropoffLat!,
            dropoffLng!,
          ) /
          1000;

      distanceKm = km;
      estimatedPrice = 500 + (km * 100);
    } else {
      distanceKm = 0;
      estimatedPrice = 0;
    }
  }

  Future<void> submitOrder() async {
    final currentUser = EfataSession.instance.accountUid;

    if (currentUser == null) {
      AppNotificationBannerService.error(
        'Please login before requesting delivery.',
        title: 'Login required',
      );
      return;
    }

    final validationMessage = _bookingValidationMessage();
    if (validationMessage != null) {
      AppNotificationBannerService.error(
        validationMessage,
        title: 'Complete request',
      );
      return;
    }
    final pickupTime = scheduledPickupAt;
    if (pickupTime != null && !pickupTime.isAfter(DateTime.now())) {
      AppNotificationBannerService.error(
        'Choose a pickup time in the future.',
        title: 'Pickup time has passed',
      );
      await openSchedulePicker();
      return;
    }

    setState(() {
      isSubmitting = true;
    });

    try {
      final order = await EfataApiClient.instance.createOrder(
        pickup: pickupController.text.trim(),
        pickupLat: pickupLat!,
        pickupLng: pickupLng!,
        dropoff: dropoffController.text.trim(),
        dropoffLat: dropoffLat!,
        dropoffLng: dropoffLng!,
        item: _description,
        vehicleType: vehicleType,
        paymentMethod: paymentMethod,
        amount: estimatedPrice,
        scheduledFor: pickupTime,
        parcelPhoto: _parcelPhoto == null ? null : base64Encode(_parcelPhoto!),
      );

      if (!mounted) return;
      setState(() => _parcelPhoto = null);
      AppNotificationBannerService.success(
        'Your delivery request has been created.',
        title: 'Request sent',
      );
      await DashboardStage.show(
        context,
        TrackDeliveryScreen(orderId: order.id),
        replace: true,
      );
      return;
    } on EfataApiException catch (error) {
      AppNotificationBannerService.error(
        _apiOrderError(error.code),
        title: 'Request not sent',
      );
    } catch (_) {
      AppNotificationBannerService.error(
        'Network issue. Please try sending the delivery request again.',
      );
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
        });
      }
    }
  }

  String _apiOrderError(String code) {
    switch (code) {
      case 'account_not_found':
        return 'Finish setting up your EFATA account before requesting delivery.';
      case 'account_suspended':
      case 'account_disabled':
        return 'This account cannot create delivery requests right now.';
      case 'invalid_order':
        return 'Check the delivery details and try again.';
      case 'session_invalid':
        return 'Your session expired. Sign in again to continue.';
      default:
        return 'Network issue. Please try sending the delivery request again.';
    }
  }

  String? _bookingValidationMessage() {
    final pickupText = pickupController.text.trim();
    final dropoffText = dropoffController.text.trim();
    final itemText = itemController.text.trim();

    if (pickupText.isEmpty || pickupLat == null || pickupLng == null) {
      return 'Choose a pickup location from suggestions, current location, or map.';
    }

    if (dropoffText.isEmpty || dropoffLat == null || dropoffLng == null) {
      return 'Choose a drop-off location from suggestions, current location, or map.';
    }

    if (_from == _to) return 'Choose different pickup and destination points.';
    if (_description.length > 2000)
      return 'Please shorten the load description.';
    if (itemText.isEmpty) {
      return 'Tell us what you are sending before requesting delivery.';
    }

    return null;
  }

  Future<void> openSchedulePicker() async {
    if (widget.busHire) {
      await _busSchedule();
      return;
    }
    final result = await showModalBottomSheet<_PickupSchedule>(
      context: context,
      isScrollControlled: true,
      backgroundColor: EfataPalette.white,
      builder: (_) => _SchedulePickupSheet(
        initialDate: scheduledPickupAt,
        pickupLabel: pickupController.text.trim(),
        hasExactPickup: pickupLat != null && pickupLng != null,
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      scheduledPickupAt = result.dateTime;
      scheduleLabel = result.label;
    });
  }

  @override
  void dispose() {
    pickupDebounce?.cancel();
    dropoffDebounce?.cancel();
    pickupController.dispose();
    dropoffController.dispose();
    _access.dispose();
    itemController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = activeSearch == 'pickup'
        ? pickupSuggestions
        : dropoffSuggestions;
    final activeIsPickup = activeSearch == 'pickup';
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showSearch = isTypingLocation && !_choosingPoint;
    final from = _from, to = _to;
    final title = widget.busHire
        ? 'Executive Bus Hire'
        : _dispatch
        ? 'Dispatch Ride'
        : 'Send Goods';
    final content = LayoutBuilder(
      builder: (context, box) {
        final editingDetails = keyboard && !showSearch && !_choosingPoint;
        return Stack(
          children: [
            Positioned.fill(
              child: DashboardMapLayer(
                map: GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: from ?? const LatLng(9.0765, 7.3986),
                    zoom: from == null ? 5.5 : 15,
                  ),
                  onMapCreated: (controller) {
                    _map = controller;
                    _fit();
                  },
                  onTap: _mapTap,
                  myLocationButtonEnabled: false,
                  mapToolbarEnabled: false,
                  zoomControlsEnabled: false,
                  padding: keyboard
                      ? EdgeInsets.zero
                      : EdgeInsets.only(
                          top: box.maxHeight * .32,
                          bottom: _panel.mapInset(box.maxHeight),
                        ),
                  markers: {
                    if (from != null)
                      Marker(
                        markerId: const MarkerId('pickup'),
                        position: from,
                        infoWindow: const InfoWindow(title: 'Pickup'),
                        icon: BitmapDescriptor.defaultMarkerWithHue(
                          BitmapDescriptor.hueGreen,
                        ),
                      ),
                    if (to != null)
                      Marker(
                        markerId: const MarkerId('destination'),
                        position: to,
                        infoWindow: const InfoWindow(title: 'Destination'),
                      ),
                  },
                  polylines: {
                    if (_route case final route?)
                      Polyline(
                        polylineId: const PolylineId('route'),
                        points: route.points,
                        width: 5,
                        color: EfataPalette.brandAccent,
                      ),
                  },
                ),
              ),
            ),
            if (!editingDetails)
              Positioned(
                top: 0,
                left: 12,
                right: 12,
                child: DashboardMotion(
                  edge: AxisDirection.up,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: box.maxHeight * (showSearch ? 1 : .52),
                    ),
                    child: Material(
                      elevation: 3,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: SingleChildScrollView(
                        primary: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (showSearch)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  onPressed: () {
                                    FocusScope.of(context).unfocus();
                                    setState(() => isTypingLocation = false);
                                  },
                                  icon: const Icon(Icons.close),
                                  label: const Text('Close search'),
                                ),
                              ),
                            _RouteSearchHeader(
                              scheduleLabel:
                                  widget.busHire && scheduledPickupAt == null
                                  ? 'Choose pickup time'
                                  : scheduleLabel,
                              pickupController: pickupController,
                              dropoffController: dropoffController,
                              pickupSelected: pickupLat != null,
                              dropoffSelected: dropoffLat != null,
                              onScheduleTap: openSchedulePicker,
                              onPickupFocus: () {
                                setState(() {
                                  activeSearch = 'pickup';
                                  pickupSuggestions = [];
                                  _choosingPoint = false;
                                  isTypingLocation = true;
                                });
                              },
                              onDropoffFocus: () {
                                setState(() {
                                  activeSearch = 'dropoff';
                                  dropoffSuggestions = [];
                                  _choosingPoint = false;
                                  isTypingLocation = true;
                                });
                              },
                              onPickupChanged: (value) =>
                                  onLocationTyped(value, isPickup: true),
                              onDropoffChanged: (value) =>
                                  onLocationTyped(value, isPickup: false),
                              onClearDropoff: () {
                                setState(() {
                                  activeSearch = 'dropoff';
                                  dropoffController.clear();
                                  dropoffLat = null;
                                  dropoffLng = null;
                                  dropoffSuggestions = [];
                                  _choosingPoint = false;
                                  isTypingLocation = true;
                                  calculateDistanceAndPrice();
                                });
                              },
                            ),

                            if (showSearch) ...[
                              for (final place in suggestions)
                                _PlaceSuggestionTile(
                                  suggestion: place,
                                  onTap: () => selectSuggestion(
                                    place,
                                    isPickup: activeIsPickup,
                                  ),
                                ),
                              _SearchActionTile(
                                icon: Icons.add_location_alt_outlined,
                                title: 'Choose on this map',
                                subtitle: activeIsPickup
                                    ? 'Tap your pickup point.'
                                    : 'Tap your destination.',
                                onTap: _pickOnMap,
                              ),
                              _SearchActionTile(
                                icon: Icons.my_location,
                                title: isLocatingCurrent
                                    ? 'Locating…'
                                    : 'Use my location',
                                subtitle: activeIsPickup
                                    ? 'For pickup'
                                    : 'For destination',
                                onTap: isLocatingCurrent
                                    ? null
                                    : () => useCurrentLocation(
                                        isPickup: activeIsPickup,
                                      ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (!keyboard)
              Positioned(
                right: 14,
                top: box.maxHeight * .42,
                child: DashboardMotion(
                  edge: AxisDirection.right,
                  child: IconButton.filledTonal(
                    tooltip: 'Fit route',
                    onPressed: _fit,
                    icon: const Icon(Icons.center_focus_strong),
                  ),
                ),
              ),
            Positioned.fill(
              key: const ValueKey('shipment-sheet'),
              child: Offstage(
                offstage: showSearch,
                child: DashboardMotion(
                  edge: AxisDirection.left,
                  child: BookingPanel(
                    stop: _panel,
                    onSettled: (stop) => setState(() => _panel = stop),
                    editing: editingDetails,
                    title: _choosingPoint
                        ? (activeIsPickup ? 'Pin pickup' : 'Pin destination')
                        : widget.busHire
                        ? 'Group details'
                        : _dispatch
                        ? 'Parcel details'
                        : _moving
                        ? 'Home move'
                        : 'Load details',
                    amount: widget.busHire || estimatedPrice <= 0
                        ? null
                        : '₦${estimatedPrice.toStringAsFixed(0)}',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_choosingPoint || from == null || to == null)
                          Text(
                            isLocatingCurrent
                                ? 'Finding your location…'
                                : activeIsPickup
                                ? 'Tap the map to set pickup.'
                                : 'Search or tap the map for your destination.',
                          ),
                        if (_routeUnavailable)
                          const Text(
                            'Road preview unavailable. Check both pins.',
                          ),
                        if (_route case final route?)
                          Text(
                            '${route.distanceKm.toStringAsFixed(1)} km by road · ${route.durationMinutes} min',
                          ),
                        const SizedBox(height: 10),
                        if (widget.busHire)
                          BusHireRequest(
                            key: const ValueKey('bus-hire'),
                            route: from == null || to == null || from == to
                                ? null
                                : 'Pickup: ${pickupController.text} (${from.latitude}, ${from.longitude})\nDestination: ${dropoffController.text} (${to.latitude}, ${to.longitude})',
                            departure: scheduledPickupAt,
                            schedule: openSchedulePicker,
                          )
                        else ...[
                          if (!_dispatch) ...[
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _moving,
                              title: const Text('Moving home?'),
                              subtitle: const Text(
                                'Furniture, boxes and apartment moves',
                              ),
                              onChanged: (v) => setState(() => _moving = v),
                            ),
                            if (_moving) ...[
                              DropdownButtonFormField<String>(
                                initialValue: _load,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Load size',
                                ),
                                items: [
                                  for (final size in [
                                    'A few items',
                                    'Studio or one room',
                                    'Two rooms',
                                    'Three or more rooms',
                                  ])
                                    DropdownMenuItem(
                                      value: size,
                                      child: Text(
                                        size,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) => setState(() => _load = v!),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _access,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                  labelText: 'Access at both addresses',
                                  hintText: 'Floors, stairs, lifts or parking',
                                ),
                              ),
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: _helpers,
                                title: const Text('Request loading help'),
                                subtitle: const Text(
                                  'Confirm help and any extra cost with your driver.',
                                ),
                                onChanged: (v) => setState(() => _helpers = v!),
                              ),
                            ],
                          ],
                          _ShipmentDetailsSection(
                            itemController: itemController,
                            vehicleType: vehicleType,
                            dispatchRide: _dispatch,
                            paymentMethod: paymentMethod,
                            onVehicleChanged: (value) {
                              if (value == null) return;
                              setState(() => vehicleType = value);
                            },
                            onPaymentChanged: (value) {
                              if (value == null) return;
                              setState(() => paymentMethod = value);
                            },
                          ),
                          const SizedBox(height: 12),
                          _EstimateCard(
                            distanceKm: distanceKm,
                            estimatedPrice: estimatedPrice,
                            paymentMethod: paymentMethod,
                            scheduleLabel: scheduleLabel,
                          ),
                          ListTile(
                            leading: _parcelPhoto == null
                                ? const Icon(Icons.add_a_photo_outlined)
                                : Image.memory(
                                    _parcelPhoto!,
                                    width: 42,
                                    height: 42,
                                    fit: BoxFit.cover,
                                  ),
                            title: Text(
                              _parcelPhoto == null
                                  ? 'Add load photo (optional)'
                                  : 'Replace load photo',
                            ),
                            onTap: isSubmitting ? null : _chooseParcelPhoto,
                            trailing: _parcelPhoto == null
                                ? null
                                : IconButton(
                                    tooltip: 'Remove load photo',
                                    onPressed: isSubmitting
                                        ? null
                                        : () => setState(
                                            () => _parcelPhoto = null,
                                          ),
                                    icon: const Icon(Icons.close),
                                  ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: isSubmitting ? null : submitOrder,
                            icon: isSubmitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.check_circle_outline_rounded,
                                  ),
                            label: Text(
                              isSubmitting
                                  ? 'Creating request...'
                                  : 'Request Delivery',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    return widget.embedded
        ? content
        : MapWorkspace(title: Text(title), body: content);
  }
}

class _RouteSearchHeader extends StatelessWidget {
  const _RouteSearchHeader({
    required this.scheduleLabel,
    required this.pickupController,
    required this.dropoffController,
    required this.pickupSelected,
    required this.dropoffSelected,
    required this.onScheduleTap,
    required this.onPickupFocus,
    required this.onDropoffFocus,
    required this.onPickupChanged,
    required this.onDropoffChanged,
    required this.onClearDropoff,
  });

  final String scheduleLabel;
  final TextEditingController pickupController;
  final TextEditingController dropoffController;
  final bool pickupSelected;
  final bool dropoffSelected;
  final VoidCallback onScheduleTap;
  final VoidCallback onPickupFocus;
  final VoidCallback onDropoffFocus;
  final ValueChanged<String> onPickupChanged;
  final ValueChanged<String> onDropoffChanged;
  final VoidCallback onClearDropoff;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onScheduleTap,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.calendar_month_outlined, size: 19),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        scheduleLabel,
                        maxLines: 2,
                        style: TextStyle(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const _RouteDots(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    children: [
                      _SearchField(
                        controller: pickupController,
                        hint: 'Pickup location',
                        selected: pickupSelected,
                        onTap: onPickupFocus,
                        onChanged: onPickupChanged,
                      ),
                      const SizedBox(height: 8),
                      _SearchField(
                        controller: dropoffController,
                        hint: 'Where to?',
                        selected: dropoffSelected,
                        onTap: onDropoffFocus,
                        onChanged: onDropoffChanged,
                        onClear: dropoffController.text.isEmpty
                            ? null
                            : onClearDropoff,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteDots extends StatelessWidget {
  const _RouteDots();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 82,
      child: Column(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: EfataPalette.muted,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Container(
              width: 2,
              margin: const EdgeInsets.symmetric(vertical: 4),
              color: EfataPalette.outlineStrong,
            ),
          ),
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(color: EfataPalette.black),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.selected,
    required this.onTap,
    required this.onChanged,
    this.onClear,
  });

  final TextEditingController controller;
  final String hint;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onTap: onTap,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: EfataPalette.surfaceMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: EfataPalette.brandAccent, width: 1.5),
        ),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                color: EfataPalette.success,
                size: 19,
              ),
            if (onClear != null)
              IconButton(
                tooltip: 'Clear',
                icon: const Icon(Icons.close_rounded),
                onPressed: onClear,
              ),
          ],
        ),
      ),
      style: const TextStyle(
        color: EfataPalette.ink,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _PlaceSuggestionTile extends StatelessWidget {
  const _PlaceSuggestionTile({required this.suggestion, required this.onTap});

  final PlaceSuggestion suggestion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: EfataPalette.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 54,
                child: Column(
                  children: [
                    Icon(
                      suggestion.isRecent
                          ? Icons.history_rounded
                          : Icons.location_on_outlined,
                      color: EfataPalette.black,
                    ),
                    if (suggestion.distanceLabel != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        suggestion.distanceLabel!,
                        style: const TextStyle(
                          color: EfataPalette.textSubtle,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: EfataPalette.outline),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          suggestion.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: EfataPalette.ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          suggestion.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: EfataPalette.textSubtle,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchActionTile extends StatelessWidget {
  const _SearchActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: CircleAvatar(
        radius: 24,
        backgroundColor: EfataPalette.surfaceMuted,
        child: Icon(icon, color: EfataPalette.black),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: EfataPalette.ink,
          fontWeight: FontWeight.w900,
        ),
      ),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: onTap,
    );
  }
}

class _ShipmentDetailsSection extends StatelessWidget {
  const _ShipmentDetailsSection({
    required this.itemController,
    required this.vehicleType,
    required this.dispatchRide,
    required this.paymentMethod,
    required this.onVehicleChanged,
    required this.onPaymentChanged,
  });

  final TextEditingController itemController;
  final String vehicleType;
  final bool dispatchRide;
  final String paymentMethod;
  final ValueChanged<String?> onVehicleChanged;
  final ValueChanged<String?> onPaymentChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Delivery details',
              style: TextStyle(
                color: EfataPalette.ink,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: itemController,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'What are you sending?',
                hintText: 'Example: 20 bags of cement',
                prefixIcon: Icon(Icons.inventory_2_outlined),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: vehicleType,
              decoration: const InputDecoration(labelText: 'Vehicle type'),
              items: [
                for (final type in efataVehicleTypes.where(
                  (type) => dispatchRide
                      ? type == 'Motorbike'
                      : type != 'Motorbike' &&
                            (type != 'Mixer' || type == vehicleType),
                ))
                  DropdownMenuItem(value: type, child: Text(type)),
              ],
              onChanged: onVehicleChanged,
            ),
            const SizedBox(height: 8),
            if (vehicleType == 'Truck')
              const ServiceVehiclePreview(service: 'goods')
            else
              Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  label: '$vehicleType preview',
                  child: SizedBox(
                    width: 90,
                    height: 48,
                    child: VehicleIllustration(vehicleType),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: paymentMethod,
              decoration: const InputDecoration(
                labelText: 'Payment method',
                prefixIcon: Icon(Icons.payments_outlined),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'Cash on Delivery',
                  child: Text('Cash on Delivery'),
                ),
                DropdownMenuItem(
                  value: 'Bank Transfer',
                  child: Text('Bank Transfer'),
                ),
                DropdownMenuItem(
                  value: 'Pay on Pickup',
                  child: Text('Pay on Pickup'),
                ),
              ],
              onChanged: onPaymentChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _EstimateCard extends StatelessWidget {
  const _EstimateCard({
    required this.distanceKm,
    required this.estimatedPrice,
    required this.paymentMethod,
    required this.scheduleLabel,
  });

  final double distanceKm;
  final double estimatedPrice;
  final String paymentMethod;
  final String scheduleLabel;

  @override
  Widget build(BuildContext context) {
    final hasEstimate = estimatedPrice > 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: hasEstimate ? EfataPalette.mintSurface : EfataPalette.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasEstimate ? EfataPalette.greenLight : EfataPalette.outline,
        ),
      ),
      child: Column(
        children: [
          _SummaryRow(label: 'Pickup', value: scheduleLabel),
          const SizedBox(height: 10),
          _SummaryRow(
            label: 'Direct distance',
            value: '${distanceKm.toStringAsFixed(2)} km',
          ),
          const SizedBox(height: 10),
          _SummaryRow(
            label: 'Estimated price',
            value: 'NGN ${estimatedPrice.toStringAsFixed(0)}',
            isStrong: true,
          ),
          const SizedBox(height: 10),
          _SummaryRow(label: 'Payment', value: paymentMethod),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.isStrong = false,
  });

  final String label;
  final String value;
  final bool isStrong;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: EfataPalette.textSubtle,
            fontWeight: FontWeight.w700,
          ),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: EfataPalette.ink,
              fontSize: isStrong ? 18 : 14,
              fontWeight: isStrong ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _SchedulePickupSheet extends StatefulWidget {
  const _SchedulePickupSheet({
    required this.initialDate,
    required this.pickupLabel,
    required this.hasExactPickup,
  });

  final DateTime? initialDate;
  final String pickupLabel;
  final bool hasExactPickup;

  @override
  State<_SchedulePickupSheet> createState() => _SchedulePickupSheetState();
}

class _SchedulePickupSheetState extends State<_SchedulePickupSheet> {
  late DateTime selectedDay;
  late String selectedSlot;
  TimeOfDay? customTime;

  @override
  void initState() {
    super.initState();
    final initialDate = widget.initialDate;
    selectedDay = initialDate == null
        ? DateTime.now()
        : DateTime(initialDate.year, initialDate.month, initialDate.day);
    selectedSlot = _timeSlots.first;
    if (initialDate != null) {
      customTime = TimeOfDay(
        hour: initialDate.hour,
        minute: initialDate.minute,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = List.generate(5, (index) {
      final day = DateTime.now().add(Duration(days: index));
      return DateTime(day.year, day.month, day.day);
    });

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Schedule Pickup',
                    style: TextStyle(
                      color: EfataPalette.ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: widget.hasExactPickup
                      ? EfataPalette.mintSurface
                      : EfataPalette.warningSurface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: widget.hasExactPickup
                        ? EfataPalette.mint
                        : EfataPalette.warningContainer,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      widget.hasExactPickup
                          ? Icons.check_circle_rounded
                          : Icons.info_outline_rounded,
                      color: widget.hasExactPickup
                          ? EfataPalette.brandAccent
                          : EfataPalette.warning,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Exact pickup location',
                            style: TextStyle(
                              color: EfataPalette.ink,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            widget.hasExactPickup
                                ? widget.pickupLabel
                                : 'Choose the pickup from suggestions, current location, or map before requesting delivery.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: EfataPalette.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 84,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: days.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final day = days[index];
                    final selected = _sameDay(day, selectedDay);
                    return _DayChoice(
                      label: index == 0
                          ? 'Today'
                          : index == 1
                          ? 'Tomorrow'
                          : _weekday(day),
                      date: '${_month(day)} ${day.day}',
                      selected: selected,
                      onTap: () => setState(() => selectedDay = day),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: _timeSlots.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1, color: EfataPalette.outline),
                  itemBuilder: (context, index) {
                    final slot = _timeSlots[index];
                    final selected = customTime == null && slot == selectedSlot;

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        slot,
                        style: const TextStyle(
                          color: EfataPalette.black,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      trailing: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? EfataPalette.black
                                : EfataPalette.textSubtle,
                            width: selected ? 7 : 2,
                          ),
                        ),
                      ),
                      onTap: () {
                        setState(() {
                          selectedSlot = slot;
                          customTime = null;
                        });
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _pickCustomTime,
                icon: const Icon(Icons.edit_calendar_rounded),
                label: Text(
                  customTime == null
                      ? 'Add exact time'
                      : 'Exact time: ${_formatTimeOfDay(customTime!)}',
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: EfataPalette.black,
                  foregroundColor: EfataPalette.white,
                ),
                onPressed: () {
                  final dateTime = customTime == null
                      ? _slotStart(selectedDay, selectedSlot)
                      : DateTime(
                          selectedDay.year,
                          selectedDay.month,
                          selectedDay.day,
                          customTime!.hour,
                          customTime!.minute,
                        );
                  final label = customTime == null
                      ? '${_dayLabel(selectedDay)}, $selectedSlot'
                      : '${_dayLabel(selectedDay)}, ${_formatTimeOfDay(customTime!)}';

                  Navigator.pop(
                    context,
                    _PickupSchedule(dateTime: dateTime, label: label),
                  );
                },
                child: const Text('Select time'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(
                    context,
                    const _PickupSchedule(dateTime: null, label: 'Pickup now'),
                  );
                },
                child: const Text('Pickup now'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickCustomTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: customTime ?? TimeOfDay.fromDateTime(DateTime.now()),
      helpText: 'Choose exact pickup time',
    );

    if (picked == null || !mounted) return;

    setState(() => customTime = picked);
  }

  bool _sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _dayLabel(DateTime day) {
    final now = DateTime.now();
    final tomorrow = now.add(const Duration(days: 1));
    if (_sameDay(day, now)) return 'Today';
    if (_sameDay(day, tomorrow)) return 'Tomorrow';
    return '${_weekday(day)} ${_month(day)} ${day.day}';
  }

  DateTime _slotStart(DateTime day, String slot) {
    final firstPart = slot.split(' - ').first;
    final pieces = firstPart.split(' ');
    final hm = pieces.first.split(':');
    var hour = int.parse(hm.first);
    final minute = int.parse(hm.last);
    final period = pieces.last;

    if (period == 'PM' && hour != 12) hour += 12;
    if (period == 'AM' && hour == 12) hour = 0;

    return DateTime(day.year, day.month, day.day, hour, minute);
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final hourOfPeriod = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hourOfPeriod:$minute $period';
  }
}

class _DayChoice extends StatelessWidget {
  const _DayChoice({
    required this.label,
    required this.date,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String date;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: 160,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: EfataPalette.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? EfataPalette.black : EfataPalette.outline,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: EfataPalette.black,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            Text(date, style: const TextStyle(color: EfataPalette.textSubtle)),
          ],
        ),
      ),
    );
  }
}

class _PickupSchedule {
  const _PickupSchedule({required this.dateTime, required this.label});

  final DateTime? dateTime;
  final String label;
}

const _timeSlots = [
  '8:00 AM - 8:30 AM',
  '8:30 AM - 9:00 AM',
  '9:00 AM - 9:30 AM',
  '9:30 AM - 10:00 AM',
  '10:00 AM - 10:30 AM',
  '10:30 AM - 11:00 AM',
  '11:00 AM - 11:30 AM',
  '11:30 AM - 12:00 PM',
  '12:00 PM - 12:30 PM',
  '12:30 PM - 1:00 PM',
  '1:00 PM - 1:30 PM',
  '1:30 PM - 2:00 PM',
  '2:00 PM - 2:30 PM',
  '2:30 PM - 3:00 PM',
  '3:00 PM - 3:30 PM',
  '3:30 PM - 4:00 PM',
  '4:00 PM - 4:30 PM',
  '4:30 PM - 5:00 PM',
  '5:00 PM - 5:30 PM',
  '5:30 PM - 6:00 PM',
  '6:00 PM - 6:30 PM',
  '6:30 PM - 7:00 PM',
  '7:00 PM - 7:30 PM',
  '7:30 PM - 8:00 PM',
];

String _weekday(DateTime date) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return days[date.weekday - 1];
}

String _month(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return months[date.month - 1];
}

String _scheduledDayLabel(DateTime day) {
  final now = DateTime.now();
  final tomorrow = now.add(const Duration(days: 1));
  bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  if (sameDay(day, now)) return 'Today';
  if (sameDay(day, tomorrow)) return 'Tomorrow';
  return '${_weekday(day)} ${_month(day)} ${day.day}';
}

String _scheduledTimeLabel(TimeOfDay time) {
  final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${time.period == DayPeriod.am ? 'AM' : 'PM'}';
}
