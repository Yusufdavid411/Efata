import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/models/efata_api_models.dart';
import '../navigation/dashboard_stage.dart';
import 'app_live_map.dart';

String _amount(double value) {
  final parts = value.toStringAsFixed(2).split('.');
  final units = parts.first.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  return '₦$units${parts.last == "00" ? "" : ".${parts.last}"}';
}

String _date(BuildContext context, DateTime date) {
  final local = date.toLocal();
  return '${MaterialLocalizations.of(context).formatMediumDate(local)} · ${TimeOfDay.fromDateTime(local).format(context)}';
}

class TripCard extends StatelessWidget {
  const TripCard({
    super.key,
    required this.order,
    required this.driver,
    required this.status,
    required this.current,
    this.onOpen,
    this.eta,
    this.expanded = false,
  });
  final EfataOrder order;
  final bool driver, current, expanded;
  final String status;
  final String? eta;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unread = driver ? order.unreadForDriver : order.unreadForCustomer;
    final canceled = {
      'canceled',
      'cancelled',
      'rejected',
    }.contains(order.status.toLowerCase());
    final tone = canceled
        ? colors.error
        : current
        ? colors.primary
        : colors.onSurfaceVariant;
    final date = current
        ? order.scheduledFor
        : order.completedAt ?? order.updatedAt ?? order.createdAt;
    final amount = _amount(order.amount);
    final label = current && order.scheduledFor?.isAfter(DateTime.now()) == true
        ? 'Scheduled'
        : status;
    final details = [
      if (order.vehicleType.isNotEmpty) order.vehicleType,
      if (order.paymentMethod.isNotEmpty) order.paymentMethod,
      if (eta != null)
        eta!
      else if ((order.durationSeconds ?? 0) > 0)
        '${(order.durationSeconds! / 60).ceil()} min',
    ];
    if (current && !expanded) {
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      );
      final open =
          onOpen ??
          () => DashboardStage.show(
            context,
            _TripPreview(order: order, driver: driver, status: status),
          );
      return Material(
        color: colors.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: PageStorageKey(
            'current-${driver ? "job" : "order"}-${order.id}',
          ),
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          iconColor: tone,
          collapsedIconColor: tone,
          title: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: tone,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                amount,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 17,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    order.dropoff,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                if (unread > 0)
                  Badge.count(
                    count: unread,
                    child: const Icon(Icons.chat_bubble_outline, size: 18),
                  ),
              ],
            ),
          ),
          children: [
            const Divider(height: 22),
            _Stop(pickup: true, address: order.pickup, expanded: true),
            const SizedBox(height: 12),
            _Stop(pickup: false, address: order.dropoff, expanded: true),
            if (order.item.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(order.item),
              ),
            if (details.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  details.join(' · '),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            if (date != null) Text('Pickup · ${_date(context, date)}'),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: open,
              icon: const Icon(Icons.route_outlined),
              label: Text(driver ? 'Open job' : 'Track order'),
            ),
          ],
        ),
      );
    }
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: expanded
            ? null
            : onOpen ??
                  () => DashboardStage.show(
                    context,
                    _TripPreview(order: order, driver: driver, status: status),
                  ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 6,
                spacing: 8,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tone.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: tone,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    amount,
                    style: theme.textTheme.titleLarge?.copyWith(
                      letterSpacing: -.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _Stop(pickup: true, address: order.pickup, expanded: expanded),
              Container(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: 9),
                child: Container(
                  height: 14,
                  width: 2,
                  color: colors.outlineVariant,
                ),
              ),
              _Stop(pickup: false, address: order.dropoff, expanded: expanded),
              if (details.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  details.join('  ·  '),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              if (expanded && order.item.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(order.item),
                ),
              if (expanded && order.paymentStatus?.isNotEmpty == true)
                Text('Payment status · ${order.paymentStatus}'),
              const Divider(height: 26),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (date != null)
                          Text(
                            '${current ? "Pickup · " : ""}${_date(context, date)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        if (unread > 0)
                          Text(
                            '$unread unread ${unread == 1 ? "message" : "messages"}',
                            style: TextStyle(
                              color: colors.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        if (!expanded)
                          Text(
                            current
                                ? (driver ? 'Open job' : 'Track order')
                                : 'View details',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        if (expanded)
                          SelectableText(
                            'Reference · ${order.id}',
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  if (!expanded)
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 20,
                      color: colors.primary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({
    required this.pickup,
    required this.address,
    required this.expanded,
  });
  final bool pickup, expanded;
  final String address;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(
          pickup ? Icons.trip_origin_rounded : Icons.location_on_rounded,
          size: 20,
          color: pickup
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurface,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pickup ? 'Pickup' : 'Drop-off',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                address,
                maxLines: expanded ? null : 2,
                overflow: expanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TripPreview extends StatelessWidget {
  const _TripPreview({
    required this.order,
    required this.driver,
    required this.status,
  });
  final EfataOrder order;
  final bool driver;
  final String status;

  @override
  Widget build(BuildContext context) {
    final hasPins =
        order.pickupLat != null &&
        order.pickupLng != null &&
        order.dropoffLat != null &&
        order.dropoffLng != null;
    return MapWorkspace(
      title: Text(driver ? 'Job details' : 'Order details'),
      body: Stack(
        children: [
          if (hasPins)
            Positioned.fill(
              child: DashboardMotion(
                child: AppLiveMap(
                  pickupPoint: LatLng(order.pickupLat!, order.pickupLng!),
                  dropoffPoint: LatLng(order.dropoffLat!, order.dropoffLng!),
                  driverPoint: null,
                  isDriverMap: driver,
                  routeStatusNearTop: true,
                ),
              ),
            ),
          DashboardMotion(
            edge: AxisDirection.down,
            child: DraggableScrollableSheet(
              initialChildSize: hasPins ? .48 : .88,
              minChildSize: .18,
              maxChildSize: .95,
              builder: (context, scroll) => Material(
                elevation: 5,
                clipBehavior: Clip.antiAlias,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.all(14),
                  children: [
                    Center(
                      child: Container(
                        height: 4,
                        width: 38,
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!hasPins)
                      const Text(
                        'Route coordinates are unavailable for this trip.',
                      ),
                    TripCard(
                      order: order,
                      driver: driver,
                      status: status,
                      current: false,
                      expanded: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
