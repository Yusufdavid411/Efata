import 'package:flutter/material.dart';

import '../../../../core/models/efata_api_models.dart';
import '../../../../shared/theme/efata_palette.dart';

enum DeliveryGroup {
  active('Active', Color(0xFF85E2BE)),
  pending('Pending', Color(0xFFFFCC83)),
  delivered('Delivered', Color(0xFFB2CFFF));

  const DeliveryGroup(this.label, this.color);
  final String label;
  final Color color;

  static DeliveryGroup? of(EfataOrder order) =>
      switch (order.status.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '')) {
        'pending' => pending,
        'accepted' || 'intransit' => active,
        'completed' => delivered,
        _ => null,
      };
}

class CustomerSummaryCard extends StatelessWidget {
  const CustomerSummaryCard({
    super.key,
    required this.orders,
    this.filter,
    this.onFilter,
  });
  final List<EfataOrder> orders;
  final DeliveryGroup? filter;
  final ValueChanged<DeliveryGroup?>? onFilter;

  @override
  Widget build(BuildContext context) {
    final counts = {for (final group in DeliveryGroup.values) group: 0};
    for (final order in orders) {
      final group = DeliveryGroup.of(order);
      if (group != null) counts[group] = counts[group]! + 1;
    }
    final theme = Theme.of(context).textTheme;
    return Material(
      color: EfataPalette.brandAccent,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'DELIVERY OVERVIEW',
                    style: theme.titleLarge?.copyWith(
                      fontSize: 16,
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (filter != null)
                  TextButton(
                    onPressed: () => onFilter?.call(null),
                    child: const Text(
                      'Show all',
                      style: TextStyle(color: Colors.white),
                    ),
                  )
                else
                  const Icon(Icons.insights_rounded, color: Colors.white70),
              ],
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Row(
                children: [
                  if (counts.values.every((n) => n == 0))
                    const Expanded(
                      child: ColoredBox(
                        color: Colors.white24,
                        child: SizedBox(height: 6),
                      ),
                    ),
                  for (final g in counts.keys)
                    if (counts[g]! > 0)
                      Expanded(
                        flex: counts[g]!,
                        child: ColoredBox(
                          color: g.color,
                          child: const SizedBox(height: 6),
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, box) {
                final vertical =
                    MediaQuery.textScalerOf(context).scale(14) * 18 >
                    box.maxWidth;
                return Flex(
                  direction: vertical ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: vertical
                      ? CrossAxisAlignment.stretch
                      : CrossAxisAlignment.start,
                  children: [
                    for (final g in counts.keys)
                      Flexible(
                        flex: vertical ? 0 : 1,
                        fit: FlexFit.tight,
                        child: Semantics(
                          selected: filter == g,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: onFilter == null || counts[g] == 0
                                ? null
                                : () => onFilter!(filter == g ? null : g),
                            child: Ink(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                color: filter == g
                                    ? Colors.white.withValues(alpha: .16)
                                    : Colors.transparent,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Flex(
                                direction: vertical
                                    ? Axis.horizontal
                                    : Axis.vertical,
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceAround,
                                children: [
                                  Text(
                                    '${counts[g]}',
                                    style: theme.headlineSmall?.copyWith(
                                      color: g.color,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    g.label,
                                    style: theme.labelMedium?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
