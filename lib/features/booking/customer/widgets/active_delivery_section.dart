import 'package:logistics_app/shared/widgets/trip_card.dart';
import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:logistics_app/shared/navigation/dashboard_stage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/models/efata_api_models.dart';
import '../../../../core/services/efata_api_client.dart';
import '../../../../core/services/google_route_service.dart';
import '../../../tracking/track_delivery_screen.dart';

class ActiveDeliverySection extends StatelessWidget {
  const ActiveDeliverySection({super.key, this.onOpenOrders});
  final VoidCallback? onOpenOrders;

  bool isCurrentOrder(String status) => _isCurrentOrder(status);

  @override
  Widget build(BuildContext context) {
    return _ApiActiveDeliverySection(onOpenOrders: onOpenOrders);
  }
}

class _ApiActiveDeliverySection extends StatefulWidget {
  const _ApiActiveDeliverySection({this.onOpenOrders});
  final VoidCallback? onOpenOrders;

  @override
  State<_ApiActiveDeliverySection> createState() =>
      _ApiActiveDeliverySectionState();
}

class _ApiActiveDeliverySectionState extends State<_ApiActiveDeliverySection> {
  late Future<EfataOrderPage> _orders;

  @override
  void initState() {
    super.initState();
    _orders = EfataApiClient.instance.listOrders();
  }

  Future<void> _refresh() async {
    final next = EfataApiClient.instance.listOrders();
    setState(() {
      _orders = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<EfataOrderPage>(
      future: _orders,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _OrderLoadError(onRetry: _refresh);
        }
        final orders = snapshot.data?.orders ?? const <EfataOrder>[];
        if (orders.isEmpty) return const _EmptyOrdersCard();
        final latest = orders.firstWhere(
          (order) => _isCurrentOrder(order.status),
          orElse: () => orders.first,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'YOUR ORDERS',
                    style: TextStyle(
                      color: EfataPalette.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _refresh,
                  tooltip: 'Refresh orders',
                  icon: const Icon(Icons.refresh_rounded),
                ),
                TextButton(
                  onPressed:
                      widget.onOpenOrders ??
                      () => Navigator.pushNamed(context, '/orders'),
                  child: const Text('See more'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OrderPreviewCard.api(
              order: latest,
              title: _isCurrentOrder(latest.status)
                  ? 'ACTIVE DELIVERY'
                  : 'MOST RECENT DELIVERY',
              isPrimary: true,
            ),
          ],
        );
      },
    );
  }
}

class OrderPreviewCard extends StatelessWidget {
  const OrderPreviewCard.api({
    super.key,
    required this.order,
    this.title,
    this.isPrimary = false,
  });
  final EfataOrder order;
  final String? title;
  final bool isPrimary;
  @override
  Widget build(BuildContext context) {
    final current = _isCurrentOrder(order.status);
    return FutureBuilder<String?>(
      future: current && order.durationSeconds == null
          ? _tripTime(order.toLegacyMap())
          : null,
      builder: (context, eta) => TripCard(
        order: order,
        driver: false,
        status: _formatStatus(order.status),
        current: current,
        eta: eta.data,
        onOpen: current
            ? () => DashboardStage.show(
                context,
                TrackDeliveryScreen(orderId: order.id),
              )
            : null,
      ),
    );
  }
}

class _OrderLoadError extends StatelessWidget {
  const _OrderLoadError({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded, color: EfataPalette.error),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Orders could not load. Check your connection and try again.',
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
      ),
    );
  }
}

bool _isCurrentOrder(String status) {
  final normalized = _normalizeStatus(status);
  return normalized == 'pending' ||
      normalized == 'accepted' ||
      normalized == 'intransit';
}

String _normalizeStatus(String status) {
  return status.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
}

String _formatStatus(String status) {
  switch (_normalizeStatus(status)) {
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
      return status.isEmpty ? 'Unknown' : status;
  }
}

double? _toDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

String _formatDuration(int minutes) {
  if (minutes <= 0) return 'time unavailable';
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  final hourLabel = hours == 1 ? '1hr' : '${hours}hrs';
  return remainder == 0 ? hourLabel : '$hourLabel ${remainder}min';
}

Future<String?> _tripTime(Map<String, dynamic> data) async {
  final pickupLat = _toDouble(data['pickupLat']);
  final pickupLng = _toDouble(data['pickupLng']);
  final dropoffLat = _toDouble(data['dropoffLat']);
  final dropoffLng = _toDouble(data['dropoffLng']);
  if (pickupLat == null ||
      pickupLng == null ||
      dropoffLat == null ||
      dropoffLng == null) {
    return null;
  }

  final route = await GoogleRouteService.routeBetween(
    pickup: LatLng(pickupLat, pickupLng),
    dropoff: LatLng(dropoffLat, dropoffLng),
    cachePrecision: 4,
  );
  if (route == null) return null;
  return _formatDuration(route.durationMinutes);
}

class _EmptyOrdersCard extends StatelessWidget {
  const _EmptyOrdersCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_outlined,
              color: Theme.of(context).colorScheme.primary,
              size: 34,
            ),
            const SizedBox(height: 10),
            const Text(
              'No orders yet',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            const Text(
              'Create your first delivery request to see it here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: EfataPalette.textSubtle),
            ),
          ],
        ),
      ),
    );
  }
}
