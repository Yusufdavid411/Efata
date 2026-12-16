import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/services/efata_api_client.dart';
import '../../../core/services/app_notification_banner_service.dart';
import '../../../core/services/location_service.dart';
import '../../../shared/widgets/ai_floating_button.dart';
import '../../../shared/widgets/app_bottom_navigation.dart';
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

  void _sendGoods({DateTime? scheduledFor}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SimpleOrderForm(initialScheduledFor: scheduledFor),
    ),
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
            ListTile(leading: const Icon(Icons.local_taxi_outlined), title: const Text('Dispatch Ride'), onTap: () => Navigator.pop(sheetContext, 'ride')),
            ListTile(leading: const Icon(Icons.directions_car_outlined), title: const Text('Efata Executive'), onTap: () => Navigator.pop(sheetContext, 'executive')),
            ListTile(leading: const Icon(Icons.local_shipping_outlined), title: const Text('Send Goods'), onTap: () => Navigator.pop(sheetContext, 'goods')),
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
    final scheduledFor = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!scheduledFor.isAfter(DateTime.now())) {
      AppNotificationBannerService.error('Choose a future time. You can schedule later today or on another day.');
      return;
    }
    final page = switch (service) {
      'ride' => RideBookingScreen(scheduleOnOpen: true, scheduledFor: scheduledFor),
      'executive' => RideBookingScreen(scheduleOnOpen: true, onlyClass: 'executive', scheduledFor: scheduledFor),
      _ => null,
    };
    if (page != null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    } else {
      _sendGoods(scheduledFor: scheduledFor);
    }
  }

  Future<void> _discover(TransportService service) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TransportDiscoveryScreen(service: service),
      ),
    );
    if (mounted && service == TransportService.passenger) {
      setState(() => _tripRefreshVersion++);
    }
  }

  Widget dashboardTab() {
    final theme = Theme.of(context);
    return Stack(
      children: [
        const Positioned.fill(child: _PassengerDashboardMap()),
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: SafeArea(
              bottom: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
                children: [
                Text(
                  'Ready to go?',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Book a ride or send something on its way.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _scheduleService,
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: const Text('Schedule'),
                  ),
                ),
                CustomerServiceGrid(
                  sendGoods: _sendGoods,
                  schedulePickup: () => _scheduleService(),
                  openTravel: () => _discover(TransportService.passenger),
                  openCargo: () => _discover(TransportService.cargo),
                  openRide: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const RideBookingScreen()),
                  ),
                  scheduleRide: _scheduleService,
                  openExecutive: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const RideBookingScreen(onlyClass: 'executive'),
                    ),
                  ),
                ),
                if (_transportBookingsPilot) ...[
                  const SizedBox(height: 20),
                  PassengerBookingsSection(
                    readBookings: EfataApiClient.instance.readTransportBookings,
                    readCommunications: EfataApiClient.instance.readTransportBookingMessages,
                    sendMessage: EfataApiClient.instance.sendTransportBookingMessage,
                    refreshVersion: _tripRefreshVersion,
                  ),
                ],
                ],
              ),
            ),
          ),
        ),
        const AIFloatingButton(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: currentIndex == 1
          ? AppBar(
              title: const Text('ORDERS', style: TextStyle(fontSize: 18)),
              automaticallyImplyLeading: false,
            )
          : null,
      bottomNavigationBar: AppBottomNavigation(
        isDriver: false,
        currentIndex: currentIndex,
        onDestinationSelected: (index) => setState(() => currentIndex = index),
      ),
      body: IndexedStack(
        index: currentIndex,
        children: [
          dashboardTab(),
          const OrderHistoryContent(),
          const SafeArea(
            bottom: false,
            child: CustomerProfileScreen(embedded: true),
          ),
        ],
      ),
    );
  }
}


class _PassengerDashboardMap extends StatefulWidget {
  const _PassengerDashboardMap();

  @override
  State<_PassengerDashboardMap> createState() => _PassengerDashboardMapState();
}

class _PassengerDashboardMapState extends State<_PassengerDashboardMap> {
  GoogleMapController? _controller;
  bool _locationGranted = false;

  @override
  void initState() {
    super.initState();
    unawaited(_centerOnCurrentLocation());
  }

  Future<void> _centerOnCurrentLocation() async {
    final access = await LocationService.requestLocationAccess();
    if (!mounted || access != LocationAccessStatus.granted) return;
    setState(() => _locationGranted = true);
    final position = await LocationService.getCurrentPosition();
    final controller = _controller;
    if (!mounted || position == null || controller == null) return;
    await controller.animateCamera(
      CameraUpdate.newLatLngZoom(LatLng(position.latitude, position.longitude), 15),
    );
  }

  @override
  Widget build(BuildContext context) => GoogleMap(
    initialCameraPosition: const CameraPosition(
      target: LatLng(9.0765, 7.3986),
      zoom: 5.5,
    ),
    myLocationEnabled: _locationGranted,
    myLocationButtonEnabled: false,
    zoomControlsEnabled: false,
    mapToolbarEnabled: false,
    onMapCreated: (controller) {
      _controller = controller;
      if (_locationGranted) unawaited(_centerOnCurrentLocation());
    },
  );
}
