import '../../shared/widgets/map_overlay_hit_gate.dart';
import '../../shared/widgets/frosted_surface.dart';
import '../../shared/widgets/notification_bell.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:logistics_app/core/services/app_notification_banner_service.dart';
import 'package:logistics_app/core/services/efata_api_client.dart';
import 'package:logistics_app/core/services/efata_session.dart';
import 'package:logistics_app/core/services/location_service.dart';

import '../../shared/navigation/dashboard_stage.dart';
import '../../core/models/efata_api_models.dart';
import 'driver_jobs_screen.dart';
import 'driver_earnings_screen.dart';
import 'driver_profile_screen.dart';
import 'widgets/available_jobs_section.dart';
import 'widgets/driver_current_job_card.dart';

class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key, this.readAccount});
  final Future<EfataAccount> Function()? readAccount;

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  bool isOnline = false;
  bool isLoadingAvailability = true;
  int currentIndex = 0;
  String verificationStatus = 'incomplete';
  bool profileCompleted = false;
  String? _verificationNote;
  StreamSubscription<Position>? driverLocationSubscription;
  DateTime? _lastApiLocationPushAt;
  Timer? _availabilityRefresh;
  int _availabilityRequest = 0;
  Position? _mapPosition;
  bool _dashboardLocationGranted = false;
  final _stage = GlobalKey<DashboardStageState>();
  bool _changingAvailability = false;

  LatLng? get _driverPoint {
    final position = _mapPosition;
    return position != null
        ? LatLng(position.latitude, position.longitude)
        : null;
  }

  void _centerMap() => _stage.currentState?.center();

  @override
  void initState() {
    super.initState();
    loadDriverAvailability();
    _availabilityRefresh = Timer.periodic(const Duration(seconds: 10), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          !isLoadingAvailability) {
        unawaited(_loadApiDriverAvailability(quiet: true));
      }
    });
  }

  void loadDriverAvailability() => unawaited(_loadApiDriverAvailability());

  Future<void> _loadApiDriverAvailability({bool quiet = false}) async {
    final request = ++_availabilityRequest;
    try {
      final account =
          await (widget.readAccount ?? EfataApiClient.instance.getMe)();
      final profile = account.driverProfile;
      final savedStatus = profile?['isOnline'] == true;
      if (!mounted || request != _availabilityRequest) return;
      final status = profile?['verificationStatus']?.toString() ?? 'incomplete';
      final justApproved =
          !isLoadingAvailability &&
          verificationStatus != 'approved' &&
          status == 'approved';
      final note = profile?['verificationNotes']?.toString();
      final correctionChanged =
          !isLoadingAvailability &&
          status != 'approved' &&
          note?.trim().isNotEmpty == true &&
          (note != _verificationNote || status != verificationStatus);
      final onlineChanged = isOnline != savedStatus;
      setState(() {
        isOnline = savedStatus;
        if (onlineChanged && !savedStatus) _mapPosition = null;
        verificationStatus = status;
        _verificationNote = profile?['verificationNotes']?.toString();
        profileCompleted = account.profileCompleted;
        isLoadingAvailability = false;
      });
      if (onlineChanged) _syncOnlineLocationTracking(savedStatus);
      if (!savedStatus &&
          _mapPosition == null &&
          _stage.currentState?.showingMap == true)
        unawaited(_loadDashboardLocation());
      if (correctionChanged) {
        AppNotificationBannerService.error(
          note!,
          title: 'Verification needs correction',
        );
      }
      if (justApproved) {
        AppNotificationBannerService.success(
          'You can now go online and receive jobs.',
          title: 'Driver approved',
        );
      }
    } catch (_) {
      if (!mounted || request != _availabilityRequest || quiet) return;
      setState(() => isLoadingAvailability = false);
      AppNotificationBannerService.error(
        'Driver status could not load. Pull down or reopen the dashboard to retry.',
        title: 'Status unavailable',
      );
    }
  }

  Future<void> _loadDashboardLocation() async {
    final access = await LocationService.requestLocationAccess(
      automatic: true,
    ).catchError((_) => LocationAccessStatus.unavailable);
    if (!mounted) return;
    if (access != LocationAccessStatus.granted) return;
    setState(() => _dashboardLocationGranted = true);
    final position = await LocationService.getCurrentPosition().catchError(
      (_) => null,
    );
    if (!mounted || position == null || isOnline) return;
    setState(() => _mapPosition = position);
    _centerMap();
  }

  Future<void> handleStatusChange(bool value) async {
    if (_changingAvailability) return;
    setState(() => _changingAvailability = true);
    try {
      await _changeAvailability(value);
    } finally {
      if (mounted) setState(() => _changingAvailability = false);
    }
  }

  Future<void> _changeAvailability(bool value) async {
    final driver = EfataSession.instance.accountUid;

    if (driver == null) return;

    if (value && verificationStatus != 'approved') {
      await _loadApiDriverAvailability(quiet: true);
      if (!mounted) return;
    }
    if (value && verificationStatus.toLowerCase() != 'approved') {
      AppNotificationBannerService.error(
        !profileCompleted
            ? 'Complete your driver profile before going online.'
            : 'Your account must be approved before receiving jobs.',
        title: 'Driver not verified',
      );
      return;
    }

    if (!value) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text("Go Offline?"),
          content: const Text("You won't receive new jobs while offline."),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Go Offline"),
            ),
          ],
        ),
      );

      if (confirm != true) return;
    }

    Position? currentPosition;
    if (value) {
      currentPosition = await _prepareDriverLocation();
      if (currentPosition == null || !mounted) return;
    }

    try {
      await EfataApiClient.instance.setDriverAvailability(
        online: value,
        lat: currentPosition?.latitude,
        lng: currentPosition?.longitude,
        heading: currentPosition?.heading,
      );

      if (!mounted) return;
      ++_availabilityRequest;
      setState(() {
        isOnline = value;
        _mapPosition = currentPosition;
      });
      _centerMap();
      _syncOnlineLocationTracking(value);
      if (!value && _stage.currentState?.showingMap == true)
        unawaited(_loadDashboardLocation());
      AppNotificationBannerService.success(
        value
            ? 'You are now receiving delivery requests.'
            : 'You will not receive new jobs while offline.',
        title: value ? 'You are online' : 'You are offline',
      );
    } catch (_) {
      AppNotificationBannerService.error(
        'Network issue. Please try updating your status again.',
      );
    }
  }

  Future<Position?> _prepareDriverLocation() async {
    final access = await LocationService.requestLocationAccess();

    if (access == LocationAccessStatus.serviceDisabled) {
      AppNotificationBannerService.error(
        'Turn on location so passengers can track their delivery.',
        title: 'Location required',
      );
      await LocationService.openLocationSettings();
      return null;
    }

    if (access == LocationAccessStatus.deniedForever) {
      AppNotificationBannerService.error(
        'Allow location permission from app settings before going online.',
        title: 'Permission required',
      );
      await LocationService.openAppSettings();
      return null;
    }

    if (access != LocationAccessStatus.granted) {
      AppNotificationBannerService.error(
        'Location permission is required before you can receive jobs.',
        title: 'Location required',
      );
      return null;
    }

    final position = await LocationService.getCurrentPosition();
    if (position == null) {
      AppNotificationBannerService.error(
        'EFATA could not read your current location. Please try again.',
        title: 'Location unavailable',
      );
    }
    return position;
  }

  Future<void> _syncOnlineLocationTracking(bool shouldTrack) async {
    final driver = EfataSession.instance.accountUid;
    if (driver == null) return;

    if (!shouldTrack) {
      final subscription = driverLocationSubscription;
      driverLocationSubscription = null;
      await subscription?.cancel();
      return;
    }

    if (driverLocationSubscription != null) return;

    final access = await LocationService.requestLocationAccess();
    if (access != LocationAccessStatus.granted ||
        !mounted ||
        !isOnline ||
        driverLocationSubscription != null) {
      return;
    }

    driverLocationSubscription = LocationService.getLiveLocationStream().listen(
      (position) {
        if (!mounted || !isOnline) return;
        if (_mapPosition == null) {
          setState(() => _mapPosition = position);
          _centerMap();
        } else {
          _mapPosition = position;
        }
        final now = DateTime.now();
        final lastPush = _lastApiLocationPushAt;
        if (lastPush != null && now.difference(lastPush).inSeconds < 5) {
          return;
        }
        _lastApiLocationPushAt = now;
        unawaited(_pushApiLocation(position));
      },
    );
  }

  Future<void> _pushApiLocation(Position position) async {
    try {
      await EfataApiClient.instance.updateDriverLocation(
        lat: position.latitude,
        lng: position.longitude,
        heading: position.heading,
      );
    } catch (_) {
      _lastApiLocationPushAt = null;
    }
  }

  @override
  void dispose() {
    _availabilityRefresh?.cancel();
    driverLocationSubscription?.cancel();
    super.dispose();
  }

  Widget verificationCard() {
    if (isLoadingAvailability) return const SizedBox.shrink();

    final status = verificationStatus.toLowerCase();
    final approved = status == 'approved';

    if (approved) return const SizedBox.shrink();

    final color = approved
        ? EfataPalette.successSwatch
        : status == 'pending'
        ? EfataPalette.warningSwatch
        : EfataPalette.errorSwatch;
    final title = !profileCompleted
        ? 'Complete driver profile'
        : status == 'pending'
        ? 'Awaiting review'
        : 'Driver approval required';
    final message =
        (_verificationNote?.trim().isNotEmpty == true && status != 'approved')
        ? 'Correction needed: $_verificationNote'
        : !profileCompleted
        ? 'Add your vehicle and contact details so admin can verify your account.'
        : status == 'pending'
        ? 'Your documents were received. Allow 24 to 48 hours for review.'
        : 'Your account must be approved before you can receive delivery requests.';

    return Material(
      key: const ValueKey("driver-verification-notice"),
      color: EfataPalette.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.pushNamed(context, '/driverOnboarding'),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.shade50,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.shade200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.shade100,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  approved
                      ? Icons.verified_user_outlined
                      : Icons.pending_actions_outlined,
                  color: color.shade700,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: color.shade900,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: const TextStyle(
                        color: EfataPalette.textSecondary,
                        height: 1.35,
                      ),
                    ),
                    if (!approved) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        children: [
                          Text(
                            'Review verification',
                            style: TextStyle(
                              color: color.shade800,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: color.shade800,
                            size: 18,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget dashboardTab(bool mapMode, VoidCallback toggle) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          DashboardMotion(
            edge: AxisDirection.up,
            child: MapOverlayContent(
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FrostedSurface(
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: EfataPalette.ink,
                        ),
                        key: const ValueKey('driver-earnings'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const DriverEarningsScreen(),
                          ),
                        ),
                        icon: const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 19,
                        ),
                        label: const Text('Earnings'),
                      ),
                    ),
                    const NotificationBell(driver: true),
                    DashboardBackgroundButton(
                      mapMode: mapMode,
                      onTap: () {
                        toggle();
                        if (!mapMode && !isOnline)
                          unawaited(_loadDashboardLocation());
                      },
                    ),
                    if (mapMode)
                      IconButton.filledTonal(
                        tooltip: 'Center on my location',
                        onPressed: _centerMap,
                        icon: const Icon(Icons.my_location),
                      ),
                    Material(
                      color: theme.colorScheme.surface,
                      shape: const StadiumBorder(),
                      child: FilledButton.icon(
                        onPressed:
                            isLoadingAvailability ||
                                _changingAvailability ||
                                (!isOnline && verificationStatus != 'approved')
                            ? null
                            : () => handleStatusChange(!isOnline),
                        icon: Icon(
                          isOnline ? Icons.wifi : Icons.wifi_off,
                          size: 18,
                        ),
                        label: Text(
                          _changingAvailability
                              ? 'Updating…'
                              : isOnline
                              ? 'Online'
                              : 'Offline',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: DashboardMotion(
              child: RefreshIndicator(
                onRefresh: _loadApiDriverAvailability,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                  children: [
                    if (isLoadingAvailability) const LinearProgressIndicator(),
                    if (!isLoadingAvailability &&
                        verificationStatus != 'approved') ...[
                      verificationCard(),
                      const SizedBox(height: 16),
                    ],
                    const DriverCurrentJobCard(),
                    const SizedBox(height: 16),
                    Text(
                      'Nearby jobs',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: mapMode
                            ? Colors.white
                            : theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (!isLoadingAvailability)
                      AvailableJobsSection(
                        isOnline: isOnline,
                        canGoOnline: verificationStatus == 'approved',
                      )
                    else
                      Text(
                        'Checking availability',
                        style: TextStyle(
                          color: mapMode
                              ? Colors.white
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ].map((child) => MapOverlayContent(child: child)).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DashboardStage(
    key: _stage,
    driver: true,
    index: currentIndex,
    onTab: (index) => setState(() => currentIndex = index),
    home: dashboardTab,
    locationGranted: _dashboardLocationGranted || isOnline,
    point: _driverPoint,
    history: const DriverJobsContent(),
    profile: DriverProfileScreen(
      embedded: true,
      onOpenJobs: () => setState(() => currentIndex = 1),
    ),
  );
}
