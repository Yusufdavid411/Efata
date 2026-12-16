import 'package:logistics_app/shared/navigation/dashboard_stage.dart';
import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';

import '../../../core/models/efata_api_models.dart';
import '../../../core/services/efata_api_client.dart';
import 'simple_order_form.dart';
import 'widgets/active_delivery_section.dart';
import 'widgets/customer_summary_card.dart';

class OrderHistoryScreen extends StatelessWidget {
  const OrderHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ORDERS', style: TextStyle(fontSize: 18)),
      ),
      body: const SafeArea(top: false, child: _ApiOrderHistoryContent()),
    );
  }
}

class OrderHistoryContent extends StatelessWidget {
  const OrderHistoryContent({super.key});
  @override
  Widget build(BuildContext context) => const _ApiOrderHistoryContent();
}

class _ApiOrderHistoryContent extends StatefulWidget {
  const _ApiOrderHistoryContent();

  @override
  State<_ApiOrderHistoryContent> createState() =>
      _ApiOrderHistoryContentState();
}

class _ApiOrderHistoryContentState extends State<_ApiOrderHistoryContent> {
  late Future<List<EfataOrder>> _orders;
  DeliveryGroup? _filter;

  @override
  void initState() {
    super.initState();
    _orders = EfataApiClient.instance.listAllOrders();
  }

  Future<void> _refresh() async {
    final next = EfataApiClient.instance.listAllOrders();
    setState(() {
      _filter = null;
      _orders = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<EfataOrder>>(
      future: _orders,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _OrderHistoryError(onRetry: _refresh);
        }

        final orders = snapshot.data ?? const <EfataOrder>[];
        if (orders.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: const [
                CustomerSummaryCard(orders: []),
                SizedBox(height: 24),
                Center(child: Text('No orders yet')),
              ],
            ),
          );
        }

        final visible = orders.where(
          (o) => _filter == null || DeliveryGroup.of(o) == _filter,
        );
        final currentOrders = visible.where(_isCurrentApiOrder).toList();
        final previousOrders = visible
            .where((o) => !_isCurrentApiOrder(o))
            .toList();
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            key: const PageStorageKey('orders-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              CustomerSummaryCard(
                orders: orders,
                filter: _filter,
                onFilter: (group) => setState(() => _filter = group),
              ),
              const SizedBox(height: 18),
              if (currentOrders.isNotEmpty) ...[
                const _SectionTitle(title: 'CURRENT ORDERS'),
                ...currentOrders.map(
                  (order) => Padding(
                    key: ValueKey(order.id),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OrderPreviewCard.api(
                      order: order,
                      title: currentOrders.first == order ? 'Active now' : null,
                      isPrimary: currentOrders.first == order,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (previousOrders.isNotEmpty) ...[
                const _SectionTitle(title: 'PREVIOUS ORDERS'),
                ...previousOrders.map(
                  (order) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        OrderPreviewCard.api(order: order),
                        if (const {
                          'canceled',
                          'cancelled',
                        }.contains(order.status.trim().toLowerCase()))
                          TextButton.icon(
                            icon: const Icon(Icons.replay),
                            label: const Text('Rebook delivery'),
                            onPressed: () async {
                              await DashboardStage.show(
                                context,
                                SimpleOrderForm(previousOrder: order),
                              );
                              if (mounted) {
                                setState(
                                  () => _orders = EfataApiClient.instance
                                      .listAllOrders(),
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

bool _isCurrentApiOrder(EfataOrder order) {
  final status = order.status.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
  return status == 'pending' || status == 'accepted' || status == 'intransit';
}

class _OrderHistoryError extends StatelessWidget {
  const _OrderHistoryError({required this.onRetry});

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
              size: 36,
            ),
            const SizedBox(height: 12),
            const Text(
              'Orders could not load.',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title,
        style: const TextStyle(
          color: EfataPalette.ink,
          fontSize: 16,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
