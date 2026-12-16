import 'package:logistics_app/shared/navigation/dashboard_stage.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import '../../shared/widgets/parcel_photo_dialog.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/models/efata_api_models.dart';
import '../../core/services/app_notification_banner_service.dart';
import '../../core/services/efata_api_client.dart';
import '../chat/chat_screen.dart';
import '../../shared/widgets/app_live_map.dart';

class TrackDeliveryScreen extends StatelessWidget {
  final String orderId;
  final bool isRide;

  const TrackDeliveryScreen({
    super.key,
    required this.orderId,
    this.isRide = false,
  });

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  String _formatStatus(String status) {
    switch (status.toLowerCase()) {
      case 'intransit':
        return 'In Transit';
      case 'accepted':
        return 'Accepted';
      case 'pending':
        return 'Pending';
      case 'completed':
        return 'Completed';
      case 'rejected':
        return 'Rejected';
      case 'canceled':
      case 'cancelled':
        return 'Canceled';
      default:
        return status;
    }
  }

  String _formatPrice(dynamic price) {
    if (price == null) return 'Not available';
    if (price is num) return 'NGN ${price.toStringAsFixed(0)}';

    final parsed = double.tryParse(price.toString());
    if (parsed == null) return price.toString();

    return 'NGN ${parsed.toStringAsFixed(0)}';
  }

  String _formatPaymentStatus(String status) {
    switch (status.toLowerCase()) {
      case 'paid':
        return 'Paid';
      case 'customersent':
        return 'Passenger sent payment';
      case 'cashdue':
        return 'Cash Due';
      case 'pending':
        return 'Pending';
      case 'failed':
        return 'Failed';
      default:
        return status;
    }
  }

  bool _canCancelOrder(String status) {
    return status.toLowerCase() == 'pending';
  }

  Future<void> _cancelPendingOrder(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel Delivery?'),
        content: const Text(
          'This will cancel the delivery request before any driver accepts it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep Request'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cancel Delivery'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await EfataApiClient.instance.transitionOrder(orderId, 'cancel');
    } on EfataApiException catch (error) {
      if (!context.mounted) return;
      AppNotificationBannerService.error(
        error.code == 'order_cannot_cancel'
            ? 'This delivery can no longer be canceled.'
            : 'The request could not be canceled. Please try again.',
        title: 'Cancel failed',
      );
      return;
    }

    if (!context.mounted) return;
    AppNotificationBannerService.success(
      'Delivery request canceled.',
      title: 'Request canceled',
    );
  }

  int _progressIndex(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 0;
      case 'accepted':
        return 1;
      case 'intransit':
        return 2;
      case 'completed':
        return 3;
      case 'rejected':
      case 'canceled':
      case 'cancelled':
        return -1;
      default:
        return 0;
    }
  }

  String _progressMessage(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'Waiting for an available driver to accept this delivery.';
      case 'accepted':
        return 'A driver has accepted the job and is preparing for pickup.';
      case 'intransit':
        return 'Your goods are moving toward the drop-off location.';
      case 'completed':
        return 'Delivery has been completed and confirmed.';
      case 'rejected':
        return 'This request was rejected. Please create another delivery.';
      case 'canceled':
      case 'cancelled':
        return 'This delivery request was canceled before assignment.';
      default:
        return 'Tracking information will update as the delivery progresses.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return MapWorkspace(
      title: Text(isRide ? 'Track Ride' : 'Track Delivery'),
      body: _ApiTrackingBody(orderId: orderId, builder: _buildTrackingBody),
    );
  }

  Widget _buildTrackingBody(BuildContext context, Map<String, dynamic> data) {
    final pickupLat = _toDouble(data['pickupLat']);
    final pickupLng = _toDouble(data['pickupLng']);
    final dropoffLat = _toDouble(data['dropoffLat']);
    final dropoffLng = _toDouble(data['dropoffLng']);
    final driverLat = _toDouble(data['driverLat']);
    final driverLng = _toDouble(data['driverLng']);

    final status = data['status']?.toString() ?? 'pending';
    final paymentMethod =
        data['paymentMethod']?.toString() ?? 'Cash on Delivery';
    final paymentStatus = data['paymentStatus']?.toString() ?? 'pending';
    final price = data['price'];
    final unreadMessages = (data['unreadForCustomer'] as num?)?.toInt() ?? 0;
    final lastMessageSenderRole =
        data['lastMessageSenderRole']?.toString() ?? '';
    final isCompleted = status.toLowerCase() == 'completed';
    final summary = _TrackingSummary(
      status: _formatStatus(status),
      message: _progressMessage(status),
      progressIndex: _progressIndex(status),
      amount: _formatPrice(price),
      payment: '$paymentMethod - ${_formatPaymentStatus(paymentStatus)}',
      unreadMessages: unreadMessages,
      chatLabel: _chatButtonLabel(
        unreadMessages,
        lastMessageSenderRole,
        'customer',
      ),
      hasDriverLocation: driverLat != null && driverLng != null,
      isCompleted: isCompleted,
      onPhoto: () => showParcelPhoto(context, orderId),
      onChat: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ChatScreen(orderId: orderId, participantRole: 'customer'),
          ),
        );
      },
      onPaymentTap: null,
      onPaymentIssueTap: null,
      onCancelTap: _canCancelOrder(status)
          ? () => _cancelPendingOrder(context)
          : null,
    );

    if (pickupLat == null ||
        pickupLng == null ||
        dropoffLat == null ||
        dropoffLng == null) {
      return Column(
        children: [
          summary,
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Map location is not available for this order, but delivery progress will keep updating here.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final pickupPoint = LatLng(pickupLat, pickupLng);
    final dropoffPoint = LatLng(dropoffLat, dropoffLng);
    final driverPoint = driverLat != null && driverLng != null
        ? LatLng(driverLat, driverLng)
        : null;
    final normalizedStatus = status.toLowerCase().replaceAll(
      RegExp(r'[\s_-]+'),
      '',
    );
    final activeTargetPoint = switch (normalizedStatus) {
      'accepted' => pickupPoint,
      'intransit' => dropoffPoint,
      _ => null,
    };
    final activeTargetLabel = switch (normalizedStatus) {
      'accepted' => 'Driver heading to pickup',
      'intransit' => 'Driver heading to drop-off',
      _ => null,
    };

    return Stack(
      children: [
        Positioned.fill(
          child: DashboardMotion(
            child: AppLiveMap(
              pickupPoint: pickupPoint,
              dropoffPoint: dropoffPoint,
              driverPoint: driverPoint,
              driverVehicleType: data['vehicleType']?.toString(),
              followDriver: normalizedStatus == 'intransit',
              activeTargetPoint: activeTargetPoint,
              activeTargetLabel: activeTargetLabel,
              showPlannedRoute: normalizedStatus != 'intransit',
              routeStatusNearTop: true,
            ),
          ),
        ),
        DashboardMotion(
          edge: AxisDirection.down,
          child: DraggableScrollableSheet(
            initialChildSize: 0.44,
            minChildSize: 0.22,
            maxChildSize: 0.78,
            builder: (context, scrollController) {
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
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: Column(
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 46,
                        height: 5,
                        decoration: BoxDecoration(
                          color: EfataPalette.outlineStrong,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 10),
                      summary,
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

typedef _TrackingBuilder =
    Widget Function(BuildContext context, Map<String, dynamic> data);

class _ApiTrackingBody extends StatefulWidget {
  const _ApiTrackingBody({required this.orderId, required this.builder});

  final String orderId;
  final _TrackingBuilder builder;

  @override
  State<_ApiTrackingBody> createState() => _ApiTrackingBodyState();
}

class _ApiTrackingBodyState extends State<_ApiTrackingBody> {
  Timer? _timer;
  EfataOrder? _order;
  EfataDriverTracking? _tracking;
  Object? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  Future<void> _refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final order = await EfataApiClient.instance.getOrder(widget.orderId);
      final normalized = order.status.toLowerCase().replaceAll(
        RegExp(r'[\s_-]+'),
        '',
      );
      EfataDriverTracking? tracking;
      if (normalized == 'accepted' || normalized == 'intransit') {
        tracking = await EfataApiClient.instance.getDriverLocation(
          widget.orderId,
        );
      }
      if (!mounted) return;
      setState(() {
        _order = order;
        _tracking = tracking;
        _error = null;
      });
      if (normalized == 'completed' || normalized == 'canceled') {
        _timer?.cancel();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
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
    final order = _order;
    if (order == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (order == null) {
      return _TrackingLoadError(onRetry: _refresh);
    }

    final data = order.toLegacyMap();
    final tracking = _tracking;
    if (tracking != null) {
      data['driverLat'] = tracking.lat;
      data['driverLng'] = tracking.lng;
      data['driverHeading'] = tracking.heading;
    }
    return widget.builder(context, data);
  }
}

class _TrackingLoadError extends StatelessWidget {
  const _TrackingLoadError({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: EfataPalette.error,
              size: 38,
            ),
            const SizedBox(height: 12),
            const Text(
              'Tracking is temporarily unavailable.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackingSummary extends StatelessWidget {
  const _TrackingSummary({
    required this.status,
    required this.message,
    required this.progressIndex,
    required this.amount,
    required this.payment,
    required this.unreadMessages,
    required this.chatLabel,
    required this.hasDriverLocation,
    required this.isCompleted,
    required this.onChat,
    required this.onPhoto,
    required this.onPaymentTap,
    required this.onPaymentIssueTap,
    required this.onCancelTap,
  });

  final String status;
  final String message;
  final int progressIndex;
  final String amount;
  final String payment;
  final int unreadMessages;
  final String chatLabel;
  final bool hasDriverLocation;
  final bool isCompleted;
  final VoidCallback onChat;
  final VoidCallback onPhoto;
  final VoidCallback? onPaymentTap;
  final VoidCallback? onPaymentIssueTap;
  final VoidCallback? onCancelTap;

  @override
  Widget build(BuildContext context) {
    final steps = const [
      ('Requested', Icons.receipt_long_outlined),
      ('Accepted', Icons.verified_outlined),
      ('In Transit', Icons.local_shipping_outlined),
      ('Delivered', Icons.check_circle_outline),
    ];
    final statusColor = progressIndex < 0
        ? EfataPalette.error
        : isCompleted
        ? EfataPalette.successText
        : Theme.of(context).colorScheme.primary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
      color: EfataPalette.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Delivery status',
                      style: TextStyle(
                        color: EfataPalette.textSubtle,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      status,
                      style: const TextStyle(
                        color: EfataPalette.ink,
                        fontSize: 23,
                        height: 1.05,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: EfataPalette.surfaceSoft,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: EfataPalette.outline),
                ),
                child: Icon(
                  hasDriverLocation
                      ? Icons.gps_fixed_rounded
                      : Icons.timeline_rounded,
                  color: statusColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: const TextStyle(
              color: EfataPalette.textSecondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _DetailPill(label: 'Amount', value: amount),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _DetailPill(label: 'Payment', value: payment),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onChat,
                  icon: _ChatBadge(count: unreadMessages),
                  label: Text(chatLabel),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onPaymentTap,
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(
                    onPaymentTap == null ? 'Payment Updated' : 'Payment Sent',
                  ),
                ),
              ),
            ],
          ),
          TextButton.icon(
            onPressed: onPhoto,
            icon: const Icon(Icons.image_outlined),
            label: const Text('Parcel photo'),
          ),
          if (onCancelTap != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onCancelTap,
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Cancel Pending Request'),
              ),
            ),
          ],
          if (onPaymentIssueTap != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onPaymentIssueTap,
                icon: const Icon(Icons.report_problem_outlined),
                label: const Text('Report Payment Issue'),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                Expanded(
                  child: _ProgressStep(
                    label: steps[i].$1,
                    icon: steps[i].$2,
                    isActive: progressIndex >= i,
                    isCurrent: progressIndex == i,
                  ),
                ),
                if (i != steps.length - 1)
                  Container(
                    width: 18,
                    height: 2,
                    color: progressIndex > i
                        ? statusColor
                        : EfataPalette.outlineStrong,
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailPill extends StatelessWidget {
  const _DetailPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: EfataPalette.surfaceBright,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: EfataPalette.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: EfataPalette.textSubtle,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: EfataPalette.ink,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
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

String _chatButtonLabel(
  int unreadMessages,
  String lastMessageSenderRole,
  String viewerRole,
) {
  if (unreadMessages == 1) return '1 new message';
  if (unreadMessages > 1) return '$unreadMessages new messages';
  if (lastMessageSenderRole == viewerRole) return 'Message sent';
  if (lastMessageSenderRole.isNotEmpty) return 'Chat updated';
  return 'Chat';
}

class _ProgressStep extends StatelessWidget {
  const _ProgressStep({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.isCurrent,
  });

  final String label;
  final IconData icon;
  final bool isActive;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final color = isActive ? EfataPalette.brandAccent : EfataPalette.muted;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: isActive ? EfataPalette.mintContainer : EfataPalette.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: isCurrent ? EfataPalette.brandAccent : color,
              width: isCurrent ? 2 : 1,
            ),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
