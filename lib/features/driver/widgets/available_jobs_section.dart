import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/models/efata_api_models.dart';
import '../../../core/services/efata_api_client.dart';
import 'package:logistics_app/core/services/efata_session.dart';
import '../../../core/services/google_route_service.dart';
import '../../../core/services/app_notification_banner_service.dart';
import '../../../shared/widgets/app_live_map.dart';
import '../driver_active_jobs_screen.dart';
import 'scheduled_pickup_label.dart';

class AvailableJobsSection extends StatefulWidget {
  final bool isOnline;
  final bool canGoOnline;

  const AvailableJobsSection({
    super.key,
    required this.isOnline,
    required this.canGoOnline,
  });

  @override
  State<AvailableJobsSection> createState() => _AvailableJobsSectionState();
}

class _AvailableJobsSectionState extends State<AvailableJobsSection> {
  List<EfataOrder> _cachedApiJobs = const [];
  final Set<String> _hiddenApiJobs = <String>{};
  LatLng? _apiDriverPoint;
  Timer? _apiRefreshTimer;
  bool _apiLoading = false;
  Object? _apiError;

  @override
  void initState() {
    super.initState();
    _syncApiRefresh();
  }

  @override
  void didUpdateWidget(covariant AvailableJobsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOnline != widget.isOnline) {
      _syncApiRefresh();
    }
  }

  @override
  void dispose() {
    _apiRefreshTimer?.cancel();
    super.dispose();
  }

  void _syncApiRefresh() {
    _apiRefreshTimer?.cancel();
    if (!widget.isOnline) return;
    _loadApiJobs();
    _apiRefreshTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _loadApiJobs(),
    );
  }

  Future<void> _loadApiJobs() async {
    if (_apiLoading || !widget.isOnline) return;
    _apiLoading = true;
    try {
      final results = await Future.wait<Object>([
        EfataApiClient.instance.getMe(),
        EfataApiClient.instance.listOrders(scope: 'available'),
      ]);
      final account = results[0] as EfataAccount;
      final page = results[1] as EfataOrderPage;
      final profile = account.driverProfile;
      final lat = _toDouble(profile?['currentLat']);
      final lng = _toDouble(profile?['currentLng']);
      if (!mounted) return;
      setState(() {
        _cachedApiJobs = page.orders
            .where((order) => !_hiddenApiJobs.contains(order.id))
            .toList(growable: false);
        _apiDriverPoint = lat != null && lng != null ? LatLng(lat, lng) : null;
        _apiError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _apiError = error);
    } finally {
      _apiLoading = false;
    }
  }

  String formatPrice(dynamic price) {
    if (price == null) return "Price not available";

    if (price is num) {
      return "NGN ${price.toStringAsFixed(0)}";
    }

    final parsed = double.tryParse(price.toString());
    if (parsed != null) {
      return "NGN ${parsed.toStringAsFixed(0)}";
    }

    return "Price not available";
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  LatLng? _pointFromData(Map<String, dynamic> data, String prefix) {
    final lat = _toDouble(data['${prefix}Lat']);
    final lng = _toDouble(data['${prefix}Lng']);
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  Future<void> acceptJob(String orderId, String driverId) async {
    try {
      await EfataApiClient.instance.transitionOrder(orderId, 'accept');
      if (!mounted) return;
      AppNotificationBannerService.success(
        'Job accepted. Opening live map.',
        title: 'Job accepted',
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DriverActiveJobsScreen(initialOrderId: orderId),
        ),
      );
    } on EfataApiException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        'current_order_active' => 'Complete your current job first.',
        'approved_online_driver_required' =>
          'Go online with an approved driver account before accepting jobs.',
        'order_unavailable' => 'Another driver has accepted this job.',
        'pickup_outside_driver_area' =>
          'This pickup is outside your current area, or your location needs refreshing.',
        _ => 'This job could not be accepted. Please try again.',
      };
      AppNotificationBannerService.error(
        message,
        title: error.code == 'current_order_active'
            ? 'Current job active'
            : 'Job unavailable',
      );
      await _loadApiJobs();
    }
    return;
  }

  Future<void> hideJobForDriver(String orderId, String driverId) async {
    final shouldReject = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: EfataPalette.white,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: EfataPalette.orangeSurface,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.block_rounded,
                        color: EfataPalette.orange,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reject this delivery?',
                            style: TextStyle(
                              color: EfataPalette.ink,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'This delivery will be removed from your available jobs. You may not see it again.',
                            style: TextStyle(
                              color: EfataPalette.textSubtle,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(sheetContext, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: EfataPalette.error,
                    foregroundColor: EfataPalette.white,
                  ),
                  icon: const Icon(Icons.block_rounded),
                  label: const Text('Reject Delivery'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => Navigator.pop(sheetContext, false),
                  child: const Text('Keep Delivery'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (shouldReject != true) return;

    setState(() {
      _hiddenApiJobs.add(orderId);
      _cachedApiJobs = _cachedApiJobs
          .where((order) => order.id != orderId)
          .toList(growable: false);
    });
    AppNotificationBannerService.info(
      'This delivery has been removed from your available jobs.',
      title: 'Delivery hidden',
      icon: Icons.visibility_off_outlined,
    );
    return;
  }

  void _showJobMapPreview({
    required LatLng pickupPoint,
    required LatLng dropoffPoint,
    required LatLng? driverPoint,
    required String pickup,
    required String dropoff,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: EfataPalette.white,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * 0.78,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Route preview',
                          style: TextStyle(
                            color: EfataPalette.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(18),
                    ),
                    child: AppLiveMap(
                      isDriverMap: true,
                      pickupPoint: pickupPoint,
                      dropoffPoint: dropoffPoint,
                      driverPoint: driverPoint,
                      activeTargetPoint: pickupPoint,
                      activeTargetLabel: 'Pickup location',
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                  decoration: const BoxDecoration(
                    color: EfataPalette.white,
                    border: Border(
                      top: BorderSide(color: EfataPalette.outline),
                    ),
                  ),
                  child: Column(
                    children: [
                      _PreviewRouteRow(label: 'Pickup', value: pickup),
                      const SizedBox(height: 10),
                      _PreviewRouteRow(label: 'Drop-off', value: dropoff),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildOfflineNotice() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.wifi_off_outlined),
        title: const Text('New requests are paused'),
        subtitle: Text(
          widget.canGoOnline
              ? 'Go online to see available jobs.'
              : 'Driver approval is required to go online.',
        ),
      ),
    );
  }

  Widget _buildJobCard(
    BuildContext context,
    String jobId,
    Map<String, dynamic> data,
    String driverId,
    LatLng? driverPoint,
  ) {
    final pickup = data['pickup']?.toString() ?? 'No pickup location';
    final dropoff = data['dropoff']?.toString() ?? 'No drop-off location';
    final item = data['item']?.toString() ?? 'No item description';
    final vehicleType = data['vehicleType']?.toString();
    final price = data['price'];
    final pickupTime = scheduledPickupLabel(context, data['scheduledPickupAt']);
    final pickupPoint = _pointFromData(data, 'pickup');
    final dropoffPoint = _pointFromData(data, 'dropoff');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: EfataPalette.mintSurface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.local_shipping_outlined,
                    color: EfataPalette.brandAccent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pickup,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: EfataPalette.ink,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 5),
                        child: Icon(
                          Icons.arrow_downward_rounded,
                          color: EfataPalette.muted,
                          size: 17,
                        ),
                      ),
                      Text(
                        dropoff,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: EfataPalette.ink,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              item,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: EfataPalette.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (pickupTime != null)
                  _JobChip(
                    icon: Icons.event_outlined,
                    label: 'Pickup: $pickupTime',
                    tone: EfataPalette.brandAccent,
                  ),
                _JobChip(
                  icon: Icons.payments_outlined,
                  label: formatPrice(price),
                  tone: EfataPalette.success,
                ),
                if (vehicleType != null && vehicleType.isNotEmpty)
                  _JobChip(
                    icon: Icons.local_shipping_outlined,
                    label: vehicleType,
                    tone: EfataPalette.textSecondary,
                  ),
                if (pickupPoint != null && dropoffPoint != null)
                  _RouteEtaChipGroup(
                    driverPoint: driverPoint,
                    pickupPoint: pickupPoint,
                    dropoffPoint: dropoffPoint,
                  ),
              ],
            ),
            if (pickupPoint != null && dropoffPoint != null) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () => _showJobMapPreview(
                  pickupPoint: pickupPoint,
                  dropoffPoint: dropoffPoint,
                  driverPoint: driverPoint,
                  pickup: pickup,
                  dropoff: dropoff,
                ),
                icon: const Icon(Icons.map_outlined),
                label: const Text('View route'),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      if (pickupTime != null) {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Accept scheduled pickup?'),
                            content: Text('Pickup: $pickupTime'),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, true),
                                child: const Text('Accept'),
                              ),
                            ],
                          ),
                        );
                        if (!mounted || confirmed != true) return;
                      }
                      await acceptJob(jobId, driverId);
                    },
                    child: const Text("Accept"),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      await hideJobForDriver(jobId, driverId);
                    },
                    child: const Text("Reject"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApiJobs(String driverId) {
    if (!widget.isOnline) return _buildOfflineNotice();
    if (_apiLoading && _cachedApiJobs.isEmpty && _apiError == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_apiError != null && _cachedApiJobs.isEmpty) {
      return _AvailableJobsError(onRetry: _loadApiJobs);
    }
    if (_cachedApiJobs.isEmpty) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.inbox_outlined),
          title: Text('No jobs right now'),
          subtitle: Text('You are online. New requests will appear here.'),
        ),
      );
    }
    return Column(
      children: _cachedApiJobs
          .map(
            (order) => _buildJobCard(
              context,
              order.id,
              order.toLegacyMap(),
              driverId,
              _apiDriverPoint,
            ),
          )
          .toList(growable: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driver = EfataSession.instance.accountUid;

    if (driver == null) {
      return const Text("Driver not logged in");
    }

    return _buildApiJobs(driver);
  }
}

class _AvailableJobsError extends StatelessWidget {
  const _AvailableJobsError({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: EfataPalette.errorSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: EfataPalette.errorContainerStrong),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, color: EfataPalette.error),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Available jobs could not load.',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            onPressed: onRetry,
            tooltip: 'Retry',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }
}

class _RouteEtaChipGroup extends StatelessWidget {
  const _RouteEtaChipGroup({
    required this.driverPoint,
    required this.pickupPoint,
    required this.dropoffPoint,
  });

  final LatLng? driverPoint;
  final LatLng pickupPoint;
  final LatLng dropoffPoint;

  String _formatDuration(int minutes) {
    if (minutes <= 0) return 'Time unavailable';
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    final hourLabel = hours == 1 ? '1hr' : '${hours}hrs';
    return remainder == 0 ? hourLabel : '$hourLabel ${remainder}min';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<GoogleRouteResult?>>(
      future: Future.wait([
        if (driverPoint != null)
          GoogleRouteService.routeBetween(
            pickup: driverPoint!,
            dropoff: pickupPoint,
            cachePrecision: 4,
          )
        else
          Future<GoogleRouteResult?>.value(null),
        GoogleRouteService.routeBetween(
          pickup: pickupPoint,
          dropoff: dropoffPoint,
          cachePrecision: 4,
        ),
      ]),
      builder: (context, snapshot) {
        final toPickup = snapshot.data?[0];
        final toDropoff = snapshot.data?[1];

        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _JobChip(
              icon: Icons.near_me_outlined,
              label: toPickup == null
                  ? 'Pickup ETA pending'
                  : 'Pickup ${_formatDuration(toPickup.durationMinutes)}',
              tone: EfataPalette.info,
            ),
            _JobChip(
              icon: Icons.route_outlined,
              label: toDropoff == null
                  ? 'Trip ETA pending'
                  : 'Trip ${_formatDuration(toDropoff.durationMinutes)}',
              tone: EfataPalette.violet,
            ),
          ],
        );
      },
    );
  }
}

class _JobChip extends StatelessWidget {
  const _JobChip({required this.icon, required this.label, required this.tone});

  final IconData icon;
  final String label;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tone.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: tone),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: tone,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewRouteRow extends StatelessWidget {
  const _PreviewRouteRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          label == 'Pickup' ? Icons.inventory_2_outlined : Icons.flag_outlined,
          color: EfataPalette.brandAccent,
          size: 19,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: EfataPalette.textSubtle,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: EfataPalette.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
