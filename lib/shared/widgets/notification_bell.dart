import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/services/efata_api_client.dart';
import '../../features/driver/driver_active_jobs_screen.dart';
import '../../features/tracking/track_delivery_screen.dart';
import '../navigation/dashboard_stage.dart';

class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key, this.driver = false});
  final bool driver;
  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  int _unread = 0;
  Timer? _timer;
  bool _loading = false;
  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed)
        _load();
    });
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final result = await EfataApiClient.instance.readNotifications();
      if (mounted)
        setState(() => _unread = (result['unreadCount'] as num?)?.toInt() ?? 0);
    } catch (_) {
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
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: 'Notifications',
    onPressed: () async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _NotificationsScreen(driver: widget.driver),
        ),
      );
      _load();
    },
    icon: Badge(
      isLabelVisible: _unread > 0,
      label: Text(_unread > 99 ? '99+' : '$_unread'),
      child: const Icon(Icons.notifications_outlined),
    ),
  );
}

class _NotificationsScreen extends StatefulWidget {
  const _NotificationsScreen({required this.driver});
  final bool driver;
  @override
  State<_NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<_NotificationsScreen> {
  late Future<Map<String, dynamic>> _items = EfataApiClient.instance
      .readNotifications();
  String? _marked;
  Future<void> _open(Map item) async {
    if (item['kind'] == 'verification') {
      await Navigator.pushNamed(context, '/driverOnboarding');
    } else if (item['orderId'] is String) {
      await DashboardStage.show(
        context,
        widget.driver
            ? DriverActiveJobsScreen(initialOrderId: item['orderId'] as String)
            : TrackDeliveryScreen(orderId: item['orderId'] as String),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return Center(
            child: FilledButton.tonal(
              onPressed: () => setState(
                () => _items = EfataApiClient.instance.readNotifications(),
              ),
              child: const Text('Retry notifications'),
            ),
          );
        final data = snapshot.data;
        if (data == null)
          return const Center(child: CircularProgressIndicator());
        final items = (data['notifications'] as List? ?? [])
            .whereType<Map>()
            .toList();
        final before = data['readBefore']?.toString();
        if (before != null && before != _marked) {
          _marked = before;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            unawaited(
              EfataApiClient.instance
                  .markNotificationsRead(before)
                  .catchError((_) {}),
            );
          });
        }
        if (items.isEmpty)
          return const Center(
            child: Text('You’re all caught up. Updates will appear here.'),
          );
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final item = items[index];
            return Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: Icon(
                  item['kind'] == 'verification'
                      ? Icons.fact_check_outlined
                      : Icons.route_outlined,
                ),
                title: Text(
                  item['title']?.toString() ?? 'EFATA update',
                  style: TextStyle(
                    fontWeight: item['unread'] == true
                        ? FontWeight.w800
                        : FontWeight.w600,
                  ),
                ),
                subtitle: Text(item['body']?.toString() ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(item),
              ),
            );
          },
        );
      },
    ),
  );
}
