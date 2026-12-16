import 'package:logistics_app/shared/navigation/dashboard_stage.dart';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/services/google_route_service.dart';
import '../../core/services/location_service.dart';

class AppLiveMap extends StatefulWidget {
  const AppLiveMap({
    super.key,
    required this.pickupPoint,
    required this.dropoffPoint,
    required this.driverPoint,
    this.isDriverMap = false,
    this.driverVehicleType,
    this.followDriver = false,
    this.activeTargetPoint,
    this.activeTargetLabel,
    this.showPlannedRoute = true,
    this.showRouteStatus = true,
    this.routeStatusNearTop = false,
    this.onVoiceNavigation,
    this.voiceNavigationActive = false,
  });

  final LatLng pickupPoint;
  final LatLng dropoffPoint;
  final LatLng? driverPoint;
  final bool isDriverMap;
  final String? driverVehicleType;
  final bool followDriver;
  final LatLng? activeTargetPoint;
  final String? activeTargetLabel;
  final bool showPlannedRoute;
  final bool showRouteStatus;
  final bool routeStatusNearTop;
  final VoidCallback? onVoiceNavigation;
  final bool voiceNavigationActive;

  @override
  State<AppLiveMap> createState() => _AppLiveMapState();
}

class _AppLiveMapState extends State<AppLiveMap> {
  final Completer<GoogleMapController> _mapController = Completer();

  GoogleRouteResult? route;
  GoogleRouteResult? activeRoute;
  LatLng? userPoint;
  String? routeError;
  String? activeRouteError;
  String? routeKey;
  String? activeRouteKey;
  int _activeRequest = 0;
  LatLng? lastFollowedDriverPoint;
  LatLng? lastActiveRouteOrigin;
  LatLng? lastActiveRouteTarget;
  DateTime? lastActiveRouteAt;
  Timer? rerouteDebounce;
  bool loadingRoute = false;
  bool loadingActiveRoute = false;
  bool locationChecked = false;
  MapType mapType = MapType.normal;
  BitmapDescriptor? driverMarkerIcon;
  bool? mapsConfigured;

  LatLng? get _driverPosition =>
      widget.driverPoint ?? (widget.isDriverMap ? userPoint : null);

  @override
  void initState() {
    super.initState();
    _initializeMap();
  }

  @override
  void didUpdateWidget(covariant AppLiveMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (mapsConfigured != true) return;

    if (oldWidget.driverVehicleType != widget.driverVehicleType) {
      _loadDriverMarker();
    }

    if (oldWidget.pickupPoint != widget.pickupPoint ||
        oldWidget.dropoffPoint != widget.dropoffPoint ||
        oldWidget.activeTargetPoint != widget.activeTargetPoint ||
        oldWidget.showPlannedRoute != widget.showPlannedRoute) {
      _loadRouteIfNeeded();
      _loadActiveRouteIfNeeded(force: true);
      _fitRouteAfterFrame();
    }

    if (oldWidget.driverPoint != widget.driverPoint ||
        oldWidget.followDriver != widget.followDriver) {
      _scheduleActiveReroute();
      if (widget.followDriver) {
        _followDriverAfterFrame();
        return;
      }
      _fitRouteAfterFrame();
    }
  }

  @override
  void dispose() {
    rerouteDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadCurrentLocation({bool centerAfterLoad = false}) async {
    final position = await LocationService.getCurrentPosition();
    if (!mounted) return;

    final nextUserPoint = position == null
        ? null
        : LatLng(position.latitude, position.longitude);

    setState(() {
      locationChecked = true;
      if (nextUserPoint != null) userPoint = nextUserPoint;
    });

    if (centerAfterLoad && nextUserPoint != null) {
      await _centerOnPoint(nextUserPoint, zoom: 17);
    }

    _loadActiveRouteIfNeeded(force: true);
  }

  Future<void> _loadRouteIfNeeded() async {
    if (!widget.showPlannedRoute) {
      setState(() {
        routeKey = null;
        route = null;
        routeError = null;
        loadingRoute = false;
      });
      return;
    }
    final nextKey = _routeKey(widget.pickupPoint, widget.dropoffPoint);
    if (nextKey == routeKey) return;

    routeKey = nextKey;
    setState(() {
      loadingRoute = true;
      route = null;
      routeError = null;
    });

    try {
      final result = await GoogleRouteService.routeBetween(
        pickup: widget.pickupPoint,
        dropoff: widget.dropoffPoint,
      );

      if (!mounted || routeKey != nextKey) return;

      setState(() {
        route = result;
        routeError = result == null ? 'Road route unavailable.' : null;
      });
    } catch (_) {
      if (!mounted || routeKey != nextKey) return;

      setState(() {
        route = null;
        routeError = 'Road route unavailable.';
      });
    } finally {
      if (mounted && routeKey == nextKey) {
        setState(() => loadingRoute = false);
      }
    }
  }

  void _scheduleActiveReroute() {
    final origin = _driverPosition;
    final target = widget.activeTargetPoint;

    if (origin == null || target == null) {
      rerouteDebounce?.cancel();
      _loadActiveRouteIfNeeded();
      return;
    }

    final targetChanged =
        lastActiveRouteTarget == null ||
        _distanceBetween(lastActiveRouteTarget!, target) > 30;
    final movedFarEnough =
        lastActiveRouteOrigin == null ||
        _distanceBetween(lastActiveRouteOrigin!, origin) >= 90;
    if (!targetChanged &&
        (!movedFarEnough || (rerouteDebounce?.isActive ?? false)))
      return;

    const debounce = Duration(milliseconds: 900);
    const minimumInterval = Duration(seconds: 25);
    final remaining = lastActiveRouteAt == null || targetChanged
        ? Duration.zero
        : minimumInterval - DateTime.now().difference(lastActiveRouteAt!);

    rerouteDebounce?.cancel();
    rerouteDebounce = Timer(remaining > debounce ? remaining : debounce, () {
      _loadActiveRouteIfNeeded(force: targetChanged);
    });
  }

  Future<void> _loadActiveRouteIfNeeded({bool force = false}) async {
    final origin = _driverPosition;
    final target = widget.activeTargetPoint;

    if (origin == null || target == null) {
      if (!mounted) return;
      _activeRequest++;
      setState(() {
        activeRoute = null;
        activeRouteError = null;
        activeRouteKey = null;
        lastActiveRouteOrigin = null;
        lastActiveRouteTarget = null;
        loadingActiveRoute = false;
      });
      return;
    }

    final nextKey = _routeKey(origin, target, precision: 4);
    if (!force && nextKey == activeRouteKey) return;
    final request = ++_activeRequest;

    activeRouteKey = nextKey;
    lastActiveRouteOrigin = origin;
    final targetChanged = lastActiveRouteTarget != target;
    lastActiveRouteTarget = target;
    lastActiveRouteAt = DateTime.now();

    setState(() {
      loadingActiveRoute = true;
      activeRouteError = null;
      if (targetChanged) activeRoute = null;
    });

    try {
      final result = await GoogleRouteService.routeBetween(
        pickup: origin,
        dropoff: target,
        cachePrecision: 4,
      );

      if (!mounted || _activeRequest != request) return;

      setState(() {
        activeRoute = result;
        activeRouteError = result == null ? 'Road route unavailable.' : null;
      });
    } catch (_) {
      if (!mounted || _activeRequest != request) return;

      setState(() {
        activeRoute = null;
        activeRouteError = 'Road route unavailable.';
      });
    } finally {
      if (mounted && _activeRequest == request) {
        setState(() => loadingActiveRoute = false);
      }
    }
  }

  String _routeKey(LatLng pickup, LatLng dropoff, {int precision = 6}) {
    return [
      pickup.latitude.toStringAsFixed(precision),
      pickup.longitude.toStringAsFixed(precision),
      dropoff.latitude.toStringAsFixed(precision),
      dropoff.longitude.toStringAsFixed(precision),
    ].join(',');
  }

  double _distanceBetween(LatLng a, LatLng b) {
    return Geolocator.distanceBetween(
      a.latitude,
      a.longitude,
      b.latitude,
      b.longitude,
    );
  }

  Future<void> _initializeMap() async {
    final configured = await _hasMapsConfiguration();
    if (!mounted) return;
    setState(() => mapsConfigured = configured);
    if (!configured) return;

    _loadDriverMarker();
    _loadCurrentLocation();
    _loadRouteIfNeeded();
    _loadActiveRouteIfNeeded(force: true);
  }

  Future<bool> _hasMapsConfiguration() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;

    const channel = MethodChannel('com.efata.app/config');
    try {
      return await channel.invokeMethod<bool>('hasGoogleMapsApiKey') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _loadDriverMarker() async {
    final vehicleType = widget.driverVehicleType;
    final icon = switch (vehicleType?.trim().toLowerCase()) {
      'car' || 'sedan' || 'suv' => Icons.directions_car_filled,
      'motorcycle' || 'motorbike' || 'bike' || 'scooter' => Icons.two_wheeler,
      'bicycle' || 'cycle' => Icons.directions_bike,
      'truck' ||
      'tipper' ||
      'petrol tanker' ||
      'van' ||
      'pickup' ||
      'mixer' => Icons.local_shipping,
      _ => null,
    };
    if (icon == null) {
      if (driverMarkerIcon != null) setState(() => driverMarkerIcon = null);
      return;
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = Offset(48, 48);
    canvas.drawCircle(center, 44, Paint()..color = EfataPalette.white);
    canvas.drawCircle(center, 38, Paint()..color = EfataPalette.mapMarkerBlue);

    final glyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          color: EfataPalette.white,
          fontSize: 45,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glyph.paint(canvas, center - Offset(glyph.width / 2, glyph.height / 2));
    glyph.dispose();

    final picture = recorder.endRecording();
    final image = await picture.toImage(96, 96);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (!mounted || vehicleType != widget.driverVehicleType || bytes == null) {
      return;
    }
    setState(() {
      driverMarkerIcon = BitmapDescriptor.bytes(
        bytes.buffer.asUint8List(),
        width: 38,
      );
    });
  }

  void _fitRouteAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_fitRoute());
    });
  }

  Future<void> _fitRoute() async {
    if (!_mapController.isCompleted) return;

    final controller = await _mapController.future;
    final points = [
      widget.pickupPoint,
      widget.dropoffPoint,
      if (widget.driverPoint != null) widget.driverPoint!,
      if (userPoint != null) userPoint!,
    ];

    points.addAll(route?.points ?? const []);
    points.addAll(activeRoute?.points ?? const []);

    final bounds = _boundsFor(points);
    await controller.animateCamera(CameraUpdate.newLatLngBounds(bounds, 64));
  }

  void _followDriverAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _followDriver());
  }

  Future<void> _followDriver({bool force = false}) async {
    if (!_mapController.isCompleted) return;

    final target = _driverPosition ?? widget.pickupPoint;
    if (!force && lastFollowedDriverPoint == target) return;

    lastFollowedDriverPoint = target;
    final controller = await _mapController.future;
    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: target, zoom: 16, tilt: 45),
      ),
    );
  }

  Future<void> _centerOnCurrentPosition() async {
    if (userPoint != null) {
      await _centerOnPoint(userPoint!, zoom: 17);
      return;
    }

    await _loadCurrentLocation(centerAfterLoad: true);
  }

  Future<void> _centerOnPoint(LatLng point, {double zoom = 16}) async {
    if (!_mapController.isCompleted) return;

    final controller = await _mapController.future;
    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: point, zoom: zoom, tilt: 45),
      ),
    );
  }

  Future<void> _showMapTypePicker() async {
    final selected = await showModalBottomSheet<MapType>(
      context: context,
      showDragHandle: true,
      backgroundColor: EfataPalette.white,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Map Type',
                  style: TextStyle(
                    color: EfataPalette.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 14),
                _MapTypeTile(
                  icon: Icons.satellite_alt_rounded,
                  title: 'Satellite',
                  subtitle: 'Best for finding exact buildings and roads.',
                  isSelected: mapType == MapType.satellite,
                  onTap: () => Navigator.pop(context, MapType.satellite),
                ),
                _MapTypeTile(
                  icon: Icons.map_outlined,
                  title: 'Default',
                  subtitle: 'Clean road map view.',
                  isSelected: mapType == MapType.normal,
                  onTap: () => Navigator.pop(context, MapType.normal),
                ),
                _MapTypeTile(
                  icon: Icons.terrain_rounded,
                  title: 'Terrain',
                  subtitle: 'Shows land shape and major routes.',
                  isSelected: mapType == MapType.terrain,
                  onTap: () => Navigator.pop(context, MapType.terrain),
                ),
                _MapTypeTile(
                  icon: Icons.layers_rounded,
                  title: 'Hybrid',
                  subtitle: 'Satellite view with road names.',
                  isSelected: mapType == MapType.hybrid,
                  onTap: () => Navigator.pop(context, MapType.hybrid),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected == null || selected == mapType || !mounted) return;

    setState(() => mapType = selected);
  }

  LatLngBounds _boundsFor(List<LatLng> points) {
    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    var minLng = points.first.longitude;
    var maxLng = points.first.longitude;

    for (final point in points.skip(1)) {
      minLat = point.latitude < minLat ? point.latitude : minLat;
      maxLat = point.latitude > maxLat ? point.latitude : maxLat;
      minLng = point.longitude < minLng ? point.longitude : minLng;
      maxLng = point.longitude > maxLng ? point.longitude : maxLng;
    }

    if (minLat == maxLat) {
      minLat -= 0.002;
      maxLat += 0.002;
    }

    if (minLng == maxLng) {
      minLng -= 0.002;
      maxLng += 0.002;
    }

    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (mapsConfigured == null && DashboardStage.of(context) != null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (mapsConfigured != true) {
      return ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: Align(
          alignment: const Alignment(0, -0.35),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: mapsConfigured == null
                ? const CircularProgressIndicator()
                : const Text(
                    'Map unavailable in this build. You can still view delivery updates.',
                    textAlign: TextAlign.center,
                  ),
          ),
        ),
      );
    }

    final routePoints = route?.points;
    final activeRoutePoints = activeRoute?.points;
    final markers = {
      Marker(
        markerId: const MarkerId('pickup'),
        position: widget.pickupPoint,
        infoWindow: const InfoWindow(title: 'Pickup'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
      ),
      Marker(
        markerId: const MarkerId('dropoff'),
        position: widget.dropoffPoint,
        infoWindow: const InfoWindow(title: 'Drop-off'),
      ),
      if (!widget.isDriverMap && widget.driverPoint != null)
        Marker(
          markerId: const MarkerId('driver'),
          position: widget.driverPoint!,
          infoWindow: const InfoWindow(title: 'Driver'),
          icon:
              driverMarkerIcon ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          anchor: driverMarkerIcon == null
              ? const Offset(0.5, 1)
              : const Offset(0.5, 0.5),
        ),
    };

    return Stack(
      children: [
        DashboardMapLayer(
          map: GoogleMap(
            padding: DashboardStage.of(context) == null
                ? EdgeInsets.zero
                : EdgeInsets.only(
                    top: 90,
                    bottom: MediaQuery.sizeOf(context).height * .35,
                  ),
            initialCameraPosition: CameraPosition(
              target: widget.driverPoint ?? widget.pickupPoint,
              zoom: 13,
            ),
            mapType: mapType,
            markers: markers,
            polylines: {
              if (routePoints != null)
                Polyline(
                  polylineId: const PolylineId('delivery-route'),
                  points: routePoints,
                  width: activeRoutePoints == null ? 6 : 4,
                  color: activeRoutePoints == null
                      ? EfataPalette.brandAccent
                      : EfataPalette.textSubtle,
                ),
              if (activeRoutePoints != null)
                Polyline(
                  polylineId: const PolylineId('driver-active-road-route'),
                  points: activeRoutePoints,
                  width: 7,
                  color: EfataPalette.info,
                ),
            },
            myLocationButtonEnabled: false,
            myLocationEnabled: userPoint != null,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: true,
            rotateGesturesEnabled: true,
            scrollGesturesEnabled: true,
            tiltGesturesEnabled: true,
            zoomGesturesEnabled: true,
            gestureRecognizers: {
              Factory<OneSequenceGestureRecognizer>(
                () => EagerGestureRecognizer(),
              ),
            },
            onMapCreated: (controller) {
              if (!_mapController.isCompleted) {
                _mapController.complete(controller);
              }
              if (widget.followDriver) {
                _followDriverAfterFrame();
              } else {
                _fitRouteAfterFrame();
              }
            },
          ),
        ),
        Positioned(
          left: 12,
          top: 12,
          child: _MapControlButton(
            icon: Icons.route_rounded,
            tooltip: 'Fit route',
            label: 'Route',
            onTap: _fitRoute,
          ),
        ),
        Positioned(
          left: 12,
          top: 84,
          child: _MapControlButton(
            icon: Icons.my_location_rounded,
            tooltip: 'My location',
            label: 'Me',
            isActive: widget.followDriver || userPoint != null,
            onTap: _centerOnCurrentPosition,
          ),
        ),
        if (widget.onVoiceNavigation != null)
          Positioned(
            left: 12,
            top: 156,
            child: _MapControlButton(
              icon: Icons.volume_up_rounded,
              tooltip: widget.voiceNavigationActive
                  ? 'Voice navigation'
                  : 'Start voice navigation',
              label: 'Voice',
              isActive: widget.voiceNavigationActive,
              onTap: widget.onVoiceNavigation!,
            ),
          ),
        Positioned(
          right: 12,
          top: 12,
          child: _MapControlButton(
            icon: Icons.layers_rounded,
            tooltip: 'Change map type',
            label: 'View',
            isActive: mapType != MapType.normal,
            onTap: _showMapTypePicker,
          ),
        ),
        Positioned(
          right: 12,
          top: 84,
          child: _MapControlButton(
            icon: Icons.navigation_rounded,
            tooltip: 'Follow driver',
            label: 'Follow',
            isActive: widget.followDriver,
            onTap: () => _followDriver(force: true),
          ),
        ),
        if (widget.showRouteStatus)
          Positioned(
            left: 12,
            right: 12,
            top: widget.routeStatusNearTop ? 144 : null,
            bottom: widget.routeStatusNearTop ? null : 12,
            child: _RouteStatusCard(
              route: route,
              activeRoute: activeRoute,
              routeError: widget.activeTargetPoint == null
                  ? routeError
                  : _driverPosition == null
                  ? 'Waiting for the driver’s location.'
                  : activeRouteError,
              loadingRoute: widget.activeTargetPoint == null
                  ? loadingRoute
                  : loadingActiveRoute,
              locationChecked: locationChecked,
              activeTargetLabel: widget.activeTargetLabel,
              isFollowing: widget.followDriver,
            ),
          ),
      ],
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.label,
    required this.onTap,
    this.isActive = false,
  });

  final IconData icon;
  final String tooltip;
  final String label;
  final VoidCallback onTap;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final color = isActive ? EfataPalette.brandAccent : EfataPalette.ink;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: EfataPalette.white,
        elevation: 2,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 54,
            height: 50,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 21),
                const SizedBox(height: 1),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MapTypeTile extends StatelessWidget {
  const _MapTypeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? EfataPalette.brandAccent : EfataPalette.inkMuted;

    return Material(
      color: isSelected ? EfataPalette.mintSurface : EfataPalette.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: EfataPalette.textSubtle,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                const Icon(
                  Icons.check_circle_rounded,
                  color: EfataPalette.success,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteStatusCard extends StatelessWidget {
  const _RouteStatusCard({
    required this.route,
    required this.activeRoute,
    required this.routeError,
    required this.loadingRoute,
    required this.locationChecked,
    required this.activeTargetLabel,
    required this.isFollowing,
  });

  final GoogleRouteResult? route;
  final GoogleRouteResult? activeRoute;
  final String? routeError;
  final bool loadingRoute;
  final bool locationChecked;
  final String? activeTargetLabel;
  final bool isFollowing;

  String _formatDuration(int minutes) {
    if (minutes <= 0) return 'time unavailable';
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    final hourLabel = hours == 1 ? '1hr' : '${hours}hrs';
    return remainder == 0 ? hourLabel : '$hourLabel ${remainder}min';
  }

  @override
  Widget build(BuildContext context) {
    final displayRoute = activeTargetLabel == null ? route : activeRoute;
    final routeMessage = displayRoute != null
        ? '${displayRoute.distanceKm.toStringAsFixed(1)} km, about ${_formatDuration(displayRoute.durationMinutes)}'
        : routeError ??
              (loadingRoute ? 'Finding road route…' : 'Delivery route');
    final message = activeTargetLabel == null
        ? routeMessage
        : '$activeTargetLabel, $routeMessage';

    return Card(
      color: EfataPalette.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            if (loadingRoute)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
            else
              Icon(
                isFollowing
                    ? Icons.navigation_rounded
                    : displayRoute == null
                    ? Icons.route_outlined
                    : Icons.check_circle_outline_rounded,
                color: isFollowing || displayRoute != null
                    ? EfataPalette.brandAccent
                    : EfataPalette.textSubtle,
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: EfataPalette.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (!locationChecked)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Text(
                  'GPS...',
                  style: TextStyle(
                    color: EfataPalette.textSubtle,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
