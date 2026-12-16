import 'package:logistics_app/shared/widgets/trip_card.dart';
import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';

import '../../../core/models/efata_api_models.dart';
import '../../../core/services/efata_api_client.dart';

class DriverHistorySection extends StatelessWidget {
  const DriverHistorySection({
    super.key,
    this.showHeader = true,
    this.maxItems,
  });

  final bool showHeader;
  final int? maxItems;

  @override
  Widget build(BuildContext context) {
    return _ApiDriverHistorySection(showHeader: showHeader, maxItems: maxItems);
  }
}

class _ApiDriverHistorySection extends StatefulWidget {
  const _ApiDriverHistorySection({
    required this.showHeader,
    required this.maxItems,
  });

  final bool showHeader;
  final int? maxItems;

  @override
  State<_ApiDriverHistorySection> createState() =>
      _ApiDriverHistorySectionState();
}

class _ApiDriverHistorySectionState extends State<_ApiDriverHistorySection> {
  late Future<List<EfataOrder>> _orders;

  @override
  void initState() {
    super.initState();
    _orders = EfataApiClient.instance.listAllOrders(status: 'completed');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<EfataOrder>>(
      future: _orders,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const _HistoryStateCard(
            icon: Icons.sync_rounded,
            title: 'Loading recent jobs',
            message: 'Checking completed deliveries for this driver account.',
            isLoading: true,
          );
        }
        if (snapshot.hasError) {
          return _HistoryStateCard(
            icon: Icons.error_outline_rounded,
            title: 'Recent jobs could not load',
            message: 'Check your connection and try again.',
            tone: EfataPalette.error,
          );
        }

        final completed = [...snapshot.data ?? const <EfataOrder>[]]
          ..sort((a, b) {
            final aTime = a.completedAt ?? a.updatedAt ?? a.createdAt;
            final bTime = b.completedAt ?? b.updatedAt ?? b.createdAt;
            return (bTime ?? DateTime(1970)).compareTo(aTime ?? DateTime(1970));
          });
        final visible = widget.maxItems == null
            ? completed
            : completed.take(widget.maxItems!).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showHeader) ...[
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Recent Jobs',
                      style: TextStyle(
                        color: EfataPalette.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  if (completed.isNotEmpty)
                    Text(
                      '${completed.length} completed',
                      style: const TextStyle(
                        color: EfataPalette.textSubtle,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (widget.maxItems != null &&
                      completed.length > widget.maxItems!) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () =>
                          Navigator.pushNamed(context, '/driverJobs'),
                      child: const Text('See more'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (visible.isEmpty)
              const _HistoryStateCard(
                icon: Icons.work_history_outlined,
                title: 'No recent jobs yet',
                message: 'Completed deliveries will appear here.',
              )
            else
              ...visible.map(
                (order) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TripCard(
                    order: order,
                    driver: true,
                    current: false,
                    status: 'Completed',
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _HistoryStateCard extends StatelessWidget {
  const _HistoryStateCard({
    required this.icon,
    required this.title,
    required this.message,
    this.tone = EfataPalette.brandAccent,
    this.isLoading = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color tone;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Card(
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
                : Icon(icon, color: tone),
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
