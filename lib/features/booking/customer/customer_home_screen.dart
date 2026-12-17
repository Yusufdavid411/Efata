import '../../../shared/widgets/map_overlay_hit_gate.dart';
import '../../../shared/widgets/notification_bell.dart';
import '../../../shared/navigation/dashboard_stage.dart';

import 'package:flutter/material.dart';

import '../../../core/services/efata_api_client.dart';
import '../../../core/services/app_notification_banner_service.dart';

import '../../../shared/widgets/ai_floating_button.dart';

import '../../transport/passenger_bookings_screen.dart';
import '../../transport/transport_discovery_screen.dart';
import 'customer_profile_screen.dart';
import 'ride_booking_screen.dart';
import 'order_history_screen.dart';
import 'simple_order_form.dart';
import 'widgets/customer_service_grid.dart';

const _transportBookingsPilot = bool.fromEnvironment(
  'EFATA_TRANSPORT_BOOKINGS_PILOT',
);

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  int currentIndex = 0;
  int _tripRefreshVersion = 0;

  final _stage = GlobalKey<DashboardStageState>();

  Future<void> _open(Widget task) => _stage.currentState!.open(task);

  void _sendGoods({DateTime? scheduledFor}) =>
      _open(SimpleOrderForm(initialScheduledFor: scheduledFor));
  void _sendDispatch({DateTime? scheduledFor}) => _open(
    RideBookingScreen(scheduledFor: scheduledFor, onlyClass: 'dispatch'),
  );

  Future<void> _scheduleService() async {
    final service = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('What would you like to schedule?')),
            ListTile(
              leading: const Icon(Icons.local_taxi_outlined),
              title: const Text('Ride'),
              onTap: () => Navigator.pop(sheetContext, 'ride'),
            ),
            ListTile(
              leading: const Icon(Icons.two_wheeler_rounded),
              title: const Text('Dispatch Ride'),
              onTap: () => Navigator.pop(sheetContext, 'dispatch'),
            ),
            ListTile(
              leading: const Icon(Icons.local_shipping_outlined),
              title: const Text('Send Goods'),
              onTap: () => Navigator.pop(sheetContext, 'goods'),
            ),
          ],
        ),
      ),
    );
    if (service == null || !mounted) return;
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year, now.month, now.day),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)),
      helpText: 'Choose a service date',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 30))),
      helpText: 'Choose a pickup time',
    );
    if (time == null || !mounted) return;
    final scheduledFor = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!scheduledFor.isAfter(DateTime.now())) {
      AppNotificationBannerService.error(
        'Choose a future time. You can schedule later today or on another day.',
      );
      return;
    }
    final page = switch (service) {
      'ride' => RideBookingScreen(
        scheduleOnOpen: true,
        scheduledFor: scheduledFor,
      ),
      _ => null,
    };
    if (page != null) {
      await _open(page);
    } else if (service == 'dispatch') {
      _sendDispatch(scheduledFor: scheduledFor);
    } else {
      _sendGoods(scheduledFor: scheduledFor);
    }
  }

  Future<void> _discover(TransportService service) async {
    await _open(TransportDiscoveryScreen(service: service));
    if (mounted && service == TransportService.passenger) {
      setState(() => _tripRefreshVersion++);
    }
  }

  Widget dashboardTab(bool mapMode, VoidCallback toggle) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 96),
                child: MapOverlayContent(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DashboardMotion(
                        edge: AxisDirection.up,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Ready to go?',
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          color: mapMode
                                              ? Colors.white
                                              : const Color(0xFF122525),
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -.6,
                                        ),
                                  ),
                                ),
                                const NotificationBell(),
                                DashboardBackgroundButton(
                                  mapMode: mapMode,
                                  onTap: toggle,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            FilledButton.tonalIcon(
                              onPressed: _scheduleService,
                              icon: const Icon(
                                Icons.calendar_month_outlined,
                                size: 20,
                              ),
                              label: const Text('Schedule'),
                            ),
                            const SizedBox(height: 18),
                          ],
                        ),
                      ),
                      DashboardMotion(
                        child: CustomerServiceGrid(
                          mapMode: mapMode,
                          sendGoods: _sendGoods,
                          openTravel: () =>
                              _discover(TransportService.passenger),
                          openCargo: () => _discover(TransportService.cargo),
                          openRide: () => _open(const RideBookingScreen()),
                          openDispatch: _sendDispatch,
                          openExecutive: () => _open(
                            const RideBookingScreen(onlyClass: 'executive'),
                          ),
                          openExecutiveBus: () =>
                              _open(const SimpleOrderForm(busHire: true)),
                        ),
                      ),
                      if (_transportBookingsPilot) ...[
                        const SizedBox(height: 20),
                        DashboardMotion(
                          child: Material(
                            borderRadius: BorderRadius.circular(18),
                            child: PassengerBookingsSection(
                              readBookings:
                                  EfataApiClient.instance.readTransportBookings,
                              readCommunications: EfataApiClient
                                  .instance
                                  .readTransportBookingMessages,
                              sendMessage: EfataApiClient
                                  .instance
                                  .sendTransportBookingMessage,
                              refreshVersion: _tripRefreshVersion,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DashboardMotion(
              edge: AxisDirection.right,
              child: Stack(children: [AIFloatingButton()]),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DashboardStage(
    key: _stage,
    driver: false,
    index: currentIndex,
    onTab: (index) => setState(() => currentIndex = index),
    home: dashboardTab,
    history: const OrderHistoryContent(),
    profile: const CustomerProfileScreen(embedded: true),
  );
}
