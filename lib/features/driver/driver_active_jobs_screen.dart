import 'package:logistics_app/shared/navigation/dashboard_stage.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import '../../shared/widgets/parcel_photo_dialog.dart';
import 'widgets/scheduled_pickup_label.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:logistics_app/core/models/efata_api_models.dart';
import 'package:logistics_app/core/services/app_notification_banner_service.dart';
import 'package:logistics_app/core/services/efata_api_client.dart';
import 'package:logistics_app/core/services/efata_session.dart';
import 'package:logistics_app/core/services/location_service.dart';
import 'package:logistics_app/core/services/voice_navigation_control_service.dart';
import 'package:logistics_app/shared/widgets/app_live_map.dart';

import '../chat/chat_screen.dart';
import 'driver_voice_navigation_screen.dart';

class DriverActiveJobsScreen extends StatefulWidget {
  const DriverActiveJobsScreen({super.key, this.initialOrderId});

  final String? initialOrderId;

  @override
  State<DriverActiveJobsScreen> createState() => _DriverActiveJobsScreenState();
}

class _DriverActiveJobsScreenState extends State<DriverActiveJobsScreen> {
  StreamSubscription<Position>? locationSubscription;
  String? trackingOrderId;
  DateTime? _lastApiLocationPushAt;
  bool _withdrawing = false;
  bool _starting = false;

  Future<void> _withdrawJob(String id) async {
    if (_withdrawing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Withdraw from this delivery?'),
        content: const Text(
          'This cancels the order so the passenger can rebook.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep job'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _withdrawing) return;
    setState(() => _withdrawing = true);
    try {
      await EfataApiClient.instance.transitionOrder(id, 'withdraw');
      if (!mounted) return;
      AppNotificationBannerService.success('You withdrew from the delivery.');
      DashboardStage.dismiss(context);
    } catch (_) {
      if (mounted) {
        AppNotificationBannerService.error(
          'Could not withdraw. Refresh the job and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _withdrawing = false);
    }
  }

  Future<bool> startTransit(String id) async {
    if (_starting) return false;
    final allowed = await ensureLocationPermission();
    if (!allowed) return false;

    _starting = true;
    try {
      final position = await LocationService.getCurrentPosition();

      if (position != null) {
        await EfataApiClient.instance.updateDriverLocation(
          lat: position.latitude,
          lng: position.longitude,
          heading: position.heading,
        );
      }
      if (position == null) throw StateError('location_unavailable');
      await EfataApiClient.instance.transitionOrder(id, 'start');

      startLiveLocationTracking(id);
      return true;
    } catch (_) {
      if (mounted) {
        AppNotificationBannerService.error(
          'EFATA could not start this trip. Check your internet connection and try again.',
          title: 'Start transit failed',
        );
      }
      return false;
    } finally {
      _starting = false;
    }
  }

  Future<void> completeJob(String id, Map<String, dynamic> data) async {
    final currentPaymentStatus =
        data['paymentStatus']?.toString().toLowerCase() ?? 'pending';
    bool paymentReceived = [
      'paid',
      'customersent',
    ].contains(currentPaymentStatus);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text("Complete Delivery?"),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Confirm that the goods have been delivered to the passenger.",
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: paymentReceived,
                    title: const Text("Payment received"),
                    onChanged: (value) {
                      setDialogState(() => paymentReceived = value ?? false);
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text("Cancel"),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text("Confirm"),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true) return;

    await locationSubscription?.cancel();
    locationSubscription = null;
    trackingOrderId = null;
    await VoiceNavigationControlService.stopActiveGuidance();

    try {
      await EfataApiClient.instance.transitionOrder(
        id,
        'complete',
        paymentReceived: paymentReceived,
      );

      if (!mounted) return;
      AppNotificationBannerService.success(
        'Delivery has been moved to recent jobs.',
        title: 'Trip completed',
      );
      DashboardStage.dismiss(context);
    } catch (_) {
      if (!mounted) return;
      AppNotificationBannerService.error(
        'EFATA could not close this trip. Please check your connection and try again.',
        title: 'Completion failed',
      );
    }
  }

  String formatPaymentStatus(String status) {
    switch (status.toLowerCase()) {
      case 'paid':
        return 'Paid';
      case 'customersent':
        return 'Passenger sent payment';
      case 'cashdue':
        return 'Cash Due';
      case 'pending':
        return 'Pending';
      default:
        return status;
    }
  }

  Future<bool> ensureLocationPermission() async {
    final access = await LocationService.requestLocationAccess();

    if (access == LocationAccessStatus.serviceDisabled) {
      if (mounted) {
        AppNotificationBannerService.error(
          'Turn on location so EFATA can guide you to pickup and keep the passenger updated.',
          title: 'Location needed',
        );
      }
      await LocationService.openLocationSettings();
      return false;
    }

    if (access == LocationAccessStatus.deniedForever) {
      if (mounted) {
        AppNotificationBannerService.error(
          'Allow location permission from app settings to start this trip.',
          title: 'Permission needed',
        );
      }
      await LocationService.openAppSettings();
      return false;
    }

    if (access != LocationAccessStatus.granted) {
      if (mounted) {
        AppNotificationBannerService.error(
          'Location permission is required to start this trip.',
          title: 'Permission needed',
        );
      }
      return false;
    }

    return true;
  }

  Future<void> startLiveLocationTracking(String orderId) async {
    if (trackingOrderId == orderId && locationSubscription != null) return;

    final allowed = await ensureLocationPermission();
    if (!allowed) return;

    await locationSubscription?.cancel();

    trackingOrderId = orderId;

    locationSubscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
          ),
        ).listen((position) {
          final now = DateTime.now();
          final lastPush = _lastApiLocationPushAt;
          if (lastPush != null && now.difference(lastPush).inSeconds < 5) {
            return;
          }
          _lastApiLocationPushAt = now;
          unawaited(_pushApiLocation(position));
        });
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

  String formatTime(dynamic ts) {
    final DateTime? d = ts is DateTime ? ts : null;
    if (d == null) return 'Not available';
    final hour = d.hour.toString().padLeft(2, '0');
    final minute = d.minute.toString().padLeft(2, '0');

    return "${d.day}/${d.month}/${d.year} at $hour:$minute";
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  @override
  void dispose() {
    locationSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final driver = EfataSession.instance.accountUid;

    if (driver == null) {
      return MapWorkspace(
        title: const Text("Current Job"),
        body: const Center(child: Text("Driver not logged in")),
      );
    }

    return MapWorkspace(
      title: const Text("Current Job"),
      body: _ApiDriverActiveJobBody(
        initialOrderId: widget.initialOrderId,
        builder: _buildActiveJob,
      ),
    );
  }

  Widget _buildActiveJob(
    BuildContext context,
    String orderId,
    Map<String, dynamic> data,
  ) {
    final pickup = data['pickup']?.toString() ?? 'No pickup';
    final dropoff = data['dropoff']?.toString() ?? 'No drop-off';
    final item = data['item']?.toString() ?? 'No item';
    final status = _normalizeStatus(data['status']);
    final statusLabel = _statusLabel(status);
    final vehicleType = data['vehicleType']?.toString();
    final price = data['price'];
    final paymentMethod =
        data['paymentMethod']?.toString() ?? 'Cash on Delivery';
    final paymentStatus = data['paymentStatus']?.toString() ?? 'pending';
    final unreadMessages = (data['unreadForDriver'] as num?)?.toInt() ?? 0;
    final lastMessageSenderRole =
        data['lastMessageSenderRole']?.toString() ?? '';
    final chatLabel = _chatButtonLabel(
      unreadMessages,
      lastMessageSenderRole,
      'driver',
    );
    final createdAt = data['createdAt'];
    final scheduledPickup = scheduledPickupLabel(
      context,
      data['scheduledPickupAt'],
    );
    final scheduleLabel = scheduledPickup == null
        ? data['pickupScheduleLabel']?.toString() ?? 'Pickup now'
        : 'Scheduled pickup: $scheduledPickup';
    final pickupLat = _toDouble(data['pickupLat']);
    final pickupLng = _toDouble(data['pickupLng']);
    final dropoffLat = _toDouble(data['dropoffLat']);
    final dropoffLng = _toDouble(data['dropoffLng']);
    final driverLat = _toDouble(data['driverLat']);
    final driverLng = _toDouble(data['driverLng']);
    final hasRoute =
        pickupLat != null &&
        pickupLng != null &&
        dropoffLat != null &&
        dropoffLng != null;

    if (status == 'accepted' || status == 'intransit') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        startLiveLocationTracking(orderId);
      });
    }

    final pickupPoint = hasRoute ? LatLng(pickupLat, pickupLng) : null;
    final dropoffPoint = hasRoute ? LatLng(dropoffLat, dropoffLng) : null;
    final driverPoint = driverLat != null && driverLng != null
        ? LatLng(driverLat, driverLng)
        : null;
    final activeTargetPoint = status == 'accepted' ? pickupPoint : dropoffPoint;
    final activeTargetLabel = status == 'accepted'
        ? 'Go to pickup'
        : 'Go to drop-off';
    final voiceNavigationStatus =
        data['voiceNavigationStatus']?.toString().toLowerCase() ?? '';
    final voiceNavigationActive =
        voiceNavigationStatus == 'running' ||
        voiceNavigationStatus == 'background';

    void openVoiceNavigation({required bool includePickupStop}) {
      if (!hasRoute) {
        AppNotificationBannerService.error(
          'Voice navigation needs pickup and drop-off coordinates.',
          title: 'Route unavailable',
        );
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DriverVoiceNavigationScreen(
            orderId: orderId,
            pickupLabel: pickup,
            dropoffLabel: dropoff,
            pickupLat: pickupLat,
            pickupLng: pickupLng,
            dropoffLat: dropoffLat,
            dropoffLng: dropoffLng,
            includePickupStop: includePickupStop,
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: hasRoute
              ? DashboardMotion(
                  child: AppLiveMap(
                    isDriverMap: true,
                    pickupPoint: pickupPoint!,
                    dropoffPoint: dropoffPoint!,
                    driverPoint: driverPoint,
                    followDriver: status == 'intransit',
                    activeTargetPoint: activeTargetPoint,
                    activeTargetLabel: activeTargetLabel,
                    voiceNavigationActive: voiceNavigationActive,
                    onVoiceNavigation: () {
                      () async {
                        try {
                          if (status == 'accepted') {
                            final started = await startTransit(orderId);
                            if (!started || !context.mounted) return;
                            openVoiceNavigation(includePickupStop: true);
                            return;
                          }
                          openVoiceNavigation(includePickupStop: false);
                        } catch (_) {
                          if (!context.mounted) return;
                          AppNotificationBannerService.error(
                            'Voice navigation could not start. Please check your internet connection and map setup.',
                            title: 'Navigation failed',
                          );
                        }
                      }();
                    },
                  ),
                )
              : const Padding(
                  padding: EdgeInsets.all(16),
                  child: _RouteMissingCard(),
                ),
        ),
        DashboardMotion(
          edge: AxisDirection.down,
          child: DraggableScrollableSheet(
            initialChildSize: 0.38,
            minChildSize: 0.2,
            maxChildSize: 0.78,
            builder: (context, scrollController) {
              return _DriverJobSheet(
                scrollController: scrollController,
                statusLabel: statusLabel,
                pickup: pickup,
                dropoff: dropoff,
                item: item,
                vehicleType: vehicleType,
                scheduleLabel: scheduleLabel,
                createdAtLabel: 'Created: ${formatTime(createdAt)}',
                priceLabel: price == null ? null : _formatPrice(price),
                paymentLabel:
                    '$paymentMethod (${formatPaymentStatus(paymentStatus)})',
                chatLabel: chatLabel,
                unreadMessages: unreadMessages,
                onPhoto: () => showParcelPhoto(context, orderId),
                onChat: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        orderId: orderId,
                        participantRole: 'driver',
                      ),
                    ),
                  );
                },
                primaryAction: status == 'accepted'
                    ? _DriverJobAction(
                        label:
                            vehicleType == 'Ride' ||
                                vehicleType == 'Efata Executive'
                            ? 'Start ride'
                            : 'Start trip',
                        icon: Icons.play_arrow_rounded,
                        onPressed: () async {
                          final started = await startTransit(orderId);
                          if (!started || !context.mounted) return;
                          try {
                            openVoiceNavigation(includePickupStop: true);
                          } catch (_) {
                            AppNotificationBannerService.error(
                              'Voice navigation could not start. Please check your internet connection and map setup.',
                              title: 'Navigation failed',
                            );
                          }
                        },
                      )
                    : _DriverJobAction(
                        label: 'Mark Completed',
                        icon: Icons.check_circle_outline,
                        onPressed: () => completeJob(orderId, data),
                      ),
                secondaryAction: status == 'accepted' && !_withdrawing
                    ? _DriverJobAction(
                        label: 'Withdraw from job',
                        icon: Icons.cancel_outlined,
                        onPressed: () => _withdrawJob(orderId),
                      )
                    : null,
              );
            },
          ),
        ),
      ],
    );
  }
}

typedef _ActiveJobBuilder =
    Widget Function(
      BuildContext context,
      String orderId,
      Map<String, dynamic> data,
    );

class _ApiDriverActiveJobBody extends StatefulWidget {
  const _ApiDriverActiveJobBody({
    required this.initialOrderId,
    required this.builder,
  });

  final String? initialOrderId;
  final _ActiveJobBuilder builder;

  @override
  State<_ApiDriverActiveJobBody> createState() =>
      _ApiDriverActiveJobBodyState();
}

class _ApiDriverActiveJobBodyState extends State<_ApiDriverActiveJobBody> {
  Timer? _timer;
  EfataOrder? _order;
  EfataDriverTracking? _tracking;
  Object? _error;
  bool _loading = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final page = await EfataApiClient.instance.listOrders();
      final active = page.orders.where((order) {
        final status = _normalizeStatus(order.status);
        return status == 'accepted' || status == 'intransit';
      }).toList();
      EfataOrder? selected;
      if (widget.initialOrderId != null) {
        for (final order in active) {
          if (order.id == widget.initialOrderId) {
            selected = order;
            break;
          }
        }
      }
      selected ??= active.isEmpty ? null : active.first;
      final tracking = selected == null
          ? null
          : await EfataApiClient.instance.getDriverLocation(selected.id);
      if (!mounted) return;
      setState(() {
        _order = selected;
        _tracking = tracking;
        _error = null;
        _loaded = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loaded = true;
      });
    } finally {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_order == null && _error != null) {
      return Center(
        child: FilledButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Reload current job'),
        ),
      );
    }
    final order = _order;
    if (order == null) return const Center(child: Text('No active job'));
    final data = order.toLegacyMap();
    final tracking = _tracking;
    if (tracking != null) {
      data['driverLat'] = tracking.lat;
      data['driverLng'] = tracking.lng;
      data['driverHeading'] = tracking.heading;
    }
    return widget.builder(context, order.id, data);
  }
}

String _normalizeStatus(dynamic value) {
  return value?.toString().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '') ??
      'accepted';
}

String _statusLabel(String status) {
  switch (status) {
    case 'accepted':
      return 'Accepted';
    case 'intransit':
      return 'In Transit';
    default:
      return status;
  }
}

String _formatPrice(dynamic price) {
  if (price is num) return 'NGN ${price.toStringAsFixed(0)}';

  final parsed = double.tryParse(price?.toString() ?? '');
  if (parsed != null) return 'NGN ${parsed.toStringAsFixed(0)}';

  return 'NGN ${price.toString()}';
}

String _chatButtonLabel(
  int unreadMessages,
  String lastMessageSenderRole,
  String viewerRole,
) {
  if (unreadMessages == 1) return '1 new message';
  if (unreadMessages > 1) return '$unreadMessages new messages';
  if (lastMessageSenderRole == viewerRole) return 'Message sent';
  if (lastMessageSenderRole.isNotEmpty) return 'Chat updated';
  return 'Chat with passenger';
}

class _DriverJobAction {
  const _DriverJobAction({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
}

class _DriverJobSheet extends StatefulWidget {
  const _DriverJobSheet({
    required this.scrollController,
    required this.statusLabel,
    required this.pickup,
    required this.dropoff,
    required this.item,
    required this.vehicleType,
    required this.scheduleLabel,
    required this.createdAtLabel,
    required this.priceLabel,
    required this.paymentLabel,
    required this.chatLabel,
    required this.unreadMessages,
    required this.onChat,
    required this.onPhoto,
    required this.primaryAction,
    this.secondaryAction,
  });

  final ScrollController scrollController;
  final String statusLabel;
  final String pickup;
  final String dropoff;
  final String item;
  final String? vehicleType;
  final String scheduleLabel;
  final String createdAtLabel;
  final String? priceLabel;
  final String paymentLabel;
  final String chatLabel;
  final int unreadMessages;
  final VoidCallback onChat;
  final VoidCallback onPhoto;
  final _DriverJobAction primaryAction;
  final _DriverJobAction? secondaryAction;

  @override
  State<_DriverJobSheet> createState() => _DriverJobSheetState();
}

class _DriverJobSheetState extends State<_DriverJobSheet> {
  bool showDetails = false;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: EfataPalette.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: EfataPalette.shadowSoft,
            blurRadius: 18,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          Center(
            child: Container(
              width: 46,
              height: 5,
              decoration: BoxDecoration(
                color: EfataPalette.outlineStrong,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: widget.primaryAction.onPressed,
            icon: Icon(widget.primaryAction.icon),
            label: Text(widget.primaryAction.label),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Live trip',
                  style: TextStyle(
                    color: EfataPalette.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              _StatusPill(label: widget.statusLabel),
            ],
          ),
          const SizedBox(height: 16),
          _RoutePoint(label: 'Pickup', value: widget.pickup),
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Text(
              widget.scheduleLabel,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          const SizedBox(height: 12),
          _RoutePoint(label: 'Drop-off', value: widget.dropoff),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SummaryChip(
                icon: Icons.inventory_2_outlined,
                label: widget.item,
              ),
              if (widget.priceLabel != null)
                _SummaryChip(
                  icon: Icons.payments_outlined,
                  label: widget.priceLabel!,
                ),
              if (widget.vehicleType != null && widget.vehicleType!.isNotEmpty)
                _SummaryChip(
                  icon: Icons.local_shipping_outlined,
                  label: widget.vehicleType!,
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => setState(() => showDetails = !showDetails),
            icon: Icon(
              showDetails
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
            ),
            label: Text(showDetails ? 'Hide More Details' : 'More Details'),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: EfataPalette.surfaceSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: EfataPalette.outline),
                ),
                child: Column(
                  children: [
                    _InfoRow(
                      icon: Icons.event_note_outlined,
                      value: widget.createdAtLabel,
                    ),
                    const SizedBox(height: 9),
                    _InfoRow(
                      icon: Icons.account_balance_wallet_outlined,
                      value: widget.paymentLabel,
                    ),
                  ],
                ),
              ),
            ),
            crossFadeState: showDetails
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 180),
          ),
          const SizedBox(height: 12),
          if (showDetails)
            TextButton.icon(
              onPressed: widget.onPhoto,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Parcel photo'),
            ),
          OutlinedButton.icon(
            onPressed: widget.onChat,
            icon: _ChatBadge(count: widget.unreadMessages),
            label: Text(widget.chatLabel),
          ),
          const SizedBox(height: 10),
          if (showDetails && widget.secondaryAction != null) ...[
            OutlinedButton.icon(
              onPressed: widget.secondaryAction!.onPressed,
              icon: Icon(widget.secondaryAction!.icon),
              label: Text(widget.secondaryAction!.label),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: EfataPalette.successContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: EfataPalette.successText,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 38, maxWidth: 190),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: EfataPalette.surfaceSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: EfataPalette.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: EfataPalette.textSubtle, size: 17),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: EfataPalette.inkMuted,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutePoint extends StatelessWidget {
  const _RoutePoint({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: EfataPalette.mintSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            label == 'Pickup'
                ? Icons.radio_button_checked_rounded
                : Icons.location_on_rounded,
            color: EfataPalette.brandAccent,
            size: 19,
          ),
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
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  color: EfataPalette.ink,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: EfataPalette.textSubtle, size: 19),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: EfataPalette.inkMuted,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _RouteMissingCard extends StatelessWidget {
  const _RouteMissingCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      color: EfataPalette.warningSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: EfataPalette.warningContainer),
      ),
      child: const Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.map_outlined, color: EfataPalette.warning),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Map route is unavailable because this job is missing pickup or drop-off coordinates.',
                style: TextStyle(
                  color: EfataPalette.warningText,
                  fontWeight: FontWeight.w800,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatBadge extends StatelessWidget {
  const _ChatBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) {
      return const Icon(Icons.chat_bubble_outline_rounded);
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Icon(Icons.chat_bubble_outline_rounded),
        Positioned(
          right: -9,
          top: -9,
          child: Container(
            constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: const BoxDecoration(
              color: EfataPalette.error,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              count > 9 ? '9+' : '$count',
              style: const TextStyle(
                color: EfataPalette.white,
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
