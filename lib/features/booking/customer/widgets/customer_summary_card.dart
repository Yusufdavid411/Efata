import 'package:flutter/material.dart';

import '../../../../core/models/efata_api_models.dart';

class CustomerSummaryCard extends StatelessWidget {
  const CustomerSummaryCard({super.key, required this.orders});

  final List<EfataOrder> orders;

  @override
  Widget build(BuildContext context) {
    var active = 0;
    var pending = 0;
    var completed = 0;
    for (final order in orders) {
      switch (_normalizeStatus(order.status)) {
        case 'pending':
          pending++;
        case 'accepted':
        case 'intransit':
          active++;
        case 'completed':
          completed++;
      }
    }
    return _SummaryContent(
      active: active,
      pending: pending,
      completed: completed,
    );
  }
}

class _SummaryContent extends StatelessWidget {
  const _SummaryContent({
    required this.active,
    required this.pending,
    required this.completed,
  });

  final int active;
  final int pending;
  final int completed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DELIVERY OVERVIEW',
          style: theme.textTheme.titleLarge?.copyWith(fontSize: 16),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final metric in [
                  ('Active', active),
                  ('Pending', pending),
                  ('Delivered', completed),
                ])
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '${metric.$2}',
                          style: theme.textTheme.headlineSmall,
                        ),
                        Text(
                          metric.$1,
                          style: TextStyle(color: colors.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _normalizeStatus(String status) =>
    status.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
