import 'package:flutter/material.dart';

import '../driver_earnings_screen.dart';

class DriverEarningsSummary extends StatelessWidget {
  const DriverEarningsSummary({
    super.key,
    this.compact = false,
    this.onOpenDetails,
  });

  final bool compact;
  final VoidCallback? onOpenDetails;

  void _open(BuildContext context) {
    if (onOpenDetails != null) {
      onOpenDetails!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DriverEarningsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: EdgeInsets.all(compact ? 14 : 16),
          child: Row(
            children: [
              Icon(Icons.account_balance_wallet_outlined, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Earnings', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 3),
                    Text(
                      'Tap to view lifetime earnings and withdrawals',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
