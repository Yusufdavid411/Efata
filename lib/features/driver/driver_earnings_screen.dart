import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logistics_app/core/models/efata_api_models.dart';
import 'package:logistics_app/core/services/efata_api_client.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';

class DriverEarningsScreen extends StatefulWidget {
  const DriverEarningsScreen({super.key});

  @override
  State<DriverEarningsScreen> createState() => _DriverEarningsScreenState();
}

class _DriverEarningsScreenState extends State<DriverEarningsScreen> {
  late Future<EfataDriverEarnings> _earnings =
      EfataApiClient.instance.getDriverEarnings();
  final _amountController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    _earnings = EfataApiClient.instance.getDriverEarnings();
  });

  Future<void> _withdraw(EfataDriverEarnings earnings, {bool all = false}) async {
    if (_submitting) return;
    final amount = all ? null : double.tryParse(_amountController.text.trim());
    if (!all && (amount == null || amount < earnings.minimumWithdrawal ||
        amount > earnings.withdrawable)) return;
    setState(() => _submitting = true);
    try {
      await EfataApiClient.instance.requestDriverWithdrawal(
        amount: amount,
        withdrawAll: all,
      );
      _amountController.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Withdrawal request sent to Efata for processing.')),
      );
      _reload();
    } on EfataApiException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        'minimum_withdrawal_not_met' => 'The minimum withdrawal is ₦1,000.',
        'insufficient_withdrawable_balance' => 'That amount is above your available balance.',
        _ => 'Could not submit the withdrawal request. Please try again.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not submit the withdrawal request. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _money(BuildContext context, double amount) =>
      '₦${MaterialLocalizations.of(context).formatDecimal(amount.round())}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Earnings')),
      body: FutureBuilder<EfataDriverEarnings>(
        future: _earnings,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.account_balance_wallet_outlined, size: 42),
                    const SizedBox(height: 12),
                    const Text('Earnings could not load.'),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _reload, child: const Text('Try again')),
                  ],
                ),
              ),
            );
          }
          final earnings = snapshot.data!;
          final amount = double.tryParse(_amountController.text.trim());
          final validAmount = amount != null &&
              amount >= earnings.minimumWithdrawal &&
              amount <= earnings.withdrawable;
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
              children: [
                _BalanceCard(
                  label: 'Withdrawable with Efata',
                  amount: _money(context, earnings.withdrawable),
                  icon: Icons.account_balance_wallet_outlined,
                  color: EfataPalette.brandAccent,
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Lifetime earnings', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          _money(context, earnings.lifetimeEarned),
                          style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text('${earnings.completedJobs} completed jobs · ${_money(context, earnings.thisMonth)} this month'),
                        const Divider(height: 26),
                        _BreakdownRow(
                          title: 'Paid directly by passengers',
                          subtitle: 'Cash or transfer paid to you',
                          amount: _money(context, earnings.paidDirectly),
                        ),
                        if (earnings.driverPaymentPending > 0) ...[
                          const SizedBox(height: 15),
                          _BreakdownRow(
                            title: 'Direct payments unconfirmed',
                            subtitle: 'Completed trips not marked as paid',
                            amount: _money(context, earnings.driverPaymentPending),
                          ),
                        ],
                        const SizedBox(height: 15),
                        _BreakdownRow(
                          title: 'Collected by Efata',
                          subtitle: 'Confirmed payments held for payout',
                          amount: _money(context, earnings.efataCollected),
                        ),
                        if (earnings.efataPending > 0) ...[
                          const SizedBox(height: 15),
                          _BreakdownRow(
                            title: 'Efata payments pending',
                            subtitle: 'Not available to withdraw yet',
                            amount: _money(context, earnings.efataPending),
                          ),
                        ],
                        if (earnings.reservedPayouts > 0) ...[
                          const SizedBox(height: 15),
                          _BreakdownRow(
                            title: 'Pending withdrawals',
                            subtitle: 'Already requested and being processed',
                            amount: _money(context, earnings.reservedPayouts),
                          ),
                        ],
                        if (earnings.paidOut > 0) ...[
                          const SizedBox(height: 15),
                          _BreakdownRow(
                            title: 'Withdrawals paid',
                            subtitle: 'Transferred by Efata',
                            amount: _money(context, earnings.paidOut),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Withdraw funds', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(
                          'Withdrawals are available from confirmed Efata-collected fares only. Minimum withdrawal: ₦1,000.',
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _amountController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                          ],
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Amount to withdraw',
                            prefixText: '₦ ',
                            helperText: 'Available: ${_money(context, earnings.withdrawable)}',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: !_submitting && validAmount
                                ? () => _withdraw(earnings)
                                : null,
                            icon: _submitting
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.north_east),
                            label: const Text('Request withdrawal'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: !_submitting && earnings.withdrawable >= earnings.minimumWithdrawal
                                ? () => _withdraw(earnings, all: true)
                                : null,
                            child: const Text('Withdraw all'),
                          ),
                        ),
                        if (earnings.withdrawable < earnings.minimumWithdrawal) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Withdrawals unlock when your Efata balance reaches ₦1,000.',
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Trips paid directly to you still count toward lifetime earnings, but they are not part of the Efata withdrawal balance.',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.label, required this.amount, required this.icon, required this.color});

  final String label;
  final String amount;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
    color: color.withValues(alpha: 0.1),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(amount, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({required this.title, required this.subtitle, required this.amount});

  final String title;
  final String subtitle;
  final String amount;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      const SizedBox(width: 12),
      Text(amount, style: const TextStyle(fontWeight: FontWeight.w700)),
    ],
  );
}
