import 'package:logistics_app/shared/widgets/trip_card.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:logistics_app/shared/navigation/dashboard_stage.dart';

import '../../../core/models/efata_api_models.dart';
import '../../../core/services/efata_api_client.dart';
import '../driver_active_jobs_screen.dart';

class DriverCurrentJobCard extends StatelessWidget {
  const DriverCurrentJobCard({super.key, this.showEmptyState = false});

  final bool showEmptyState;

  @override
  Widget build(BuildContext context) {
    return _ApiCurrentJobCard(showEmptyState: showEmptyState);
  }
}

class _ApiCurrentJobCard extends StatefulWidget {
  const _ApiCurrentJobCard({required this.showEmptyState});

  final bool showEmptyState;

  @override
  State<_ApiCurrentJobCard> createState() => _ApiCurrentJobCardState();
}

class _ApiCurrentJobCardState extends State<_ApiCurrentJobCard> {
  Timer? _timer;
  EfataOrder? _order;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  Future<void> _load() async {
    try {
      final page = await EfataApiClient.instance.listOrders();
      final active =
          page.orders.where((order) {
            final status = order.status.toLowerCase().replaceAll(
              RegExp(r'[\s_-]+'),
              '',
            );
            return status == 'accepted' || status == 'intransit';
          }).toList()..sort((a, b) {
            final aTime =
                a.startedAt ?? a.acceptedAt ?? a.updatedAt ?? a.createdAt;
            final bTime =
                b.startedAt ?? b.acceptedAt ?? b.updatedAt ?? b.createdAt;
            return (bTime ?? DateTime(1970)).compareTo(aTime ?? DateTime(1970));
          });
      if (!mounted) return;
      setState(() {
        _order = active.isEmpty ? null : active.first;
        _loaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loaded = true);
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
      return widget.showEmptyState
          ? const _CurrentJobStateCard(
              icon: Icons.sync_rounded,
              title: 'Checking current job',
              message: 'Your active delivery will appear here.',
              isLoading: true,
            )
          : const SizedBox.shrink();
    }
    final order = _order;
    if (order == null) {
      return widget.showEmptyState
          ? const _CurrentJobStateCard(
              icon: Icons.local_shipping_outlined,
              title: 'No current job',
              message:
                  'Accepted and in-transit deliveries will show here when assigned.',
            )
          : const SizedBox.shrink();
    }
    return TripCard(
      order: order,
      driver: true,
      current: true,
      status: _formatApiStatus(order.status),
      onOpen: () => DashboardStage.show(
        context,
        DriverActiveJobsScreen(initialOrderId: order.id),
      ),
    );
  }
}

String _formatApiStatus(String status) {
  final normalized = status.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
  return normalized == 'intransit' ? 'In Transit' : 'Accepted';
}

class _CurrentJobStateCard extends StatelessWidget {
  const _CurrentJobStateCard({
    required this.icon,
    required this.title,
    required this.message,
    this.isLoading = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                : Icon(icon, color: EfataPalette.brandAccent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: EfataPalette.ink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    message,
                    style: const TextStyle(color: EfataPalette.textSubtle),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
