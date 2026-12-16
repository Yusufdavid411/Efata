import 'package:logistics_app/features/driver/driver_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:logistics_app/core/models/efata_api_models.dart';
import 'package:logistics_app/features/booking/customer/customer_home_screen.dart';
import 'package:logistics_app/features/booking/customer/simple_order_form.dart';
import 'package:logistics_app/shared/navigation/dashboard_stage.dart';
import 'package:logistics_app/shared/theme/efata_theme.dart';
import 'package:logistics_app/shared/widgets/trip_card.dart';

void main() {
  testWidgets(
    'driver review notice stays below the controls, including when the row wraps',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final width in [320.0, 390.0]) {
        await tester.binding.setSurfaceSize(Size(width, 740));
        await tester.pumpWidget(
          MaterialApp(
            theme: EfataTheme.build(Brightness.light),
            home: DriverHomeScreen(
              readAccount: () async => EfataAccount.fromJson({
                'role': 'driver',
                'profileCompleted': true,
                'driverProfile': {
                  'verificationStatus': 'pending',
                  'isOnline': false,
                },
              }),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Awaiting review'), findsOneWidget);
        final bottom = tester
            .getBottomLeft(find.byKey(const ValueKey('driver-earnings')))
            .dy;
        final top = tester
            .getTopLeft(
              find.byKey(const ValueKey('driver-verification-notice')),
            )
            .dy;
        expect(top - bottom, greaterThanOrEqualTo(20));
        expect(find.byTooltip('Show map background'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'open services, pin pickup, switch from Ride, and return without replacing the map',
    (tester) async {
      const location = MethodChannel('flutter.baseflow.com/geolocator');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(location, (call) async => false);
      addTearDown(() => messenger.setMockMethodCallHandler(location, null));
      // A location spinner and a focused search field can animate continuously.
      Future<void> advance() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pump();
      }

      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: EfataTheme.build(Brightness.light),
          home: const CustomerHomeScreen(),
        ),
      );
      await advance();
      final map = tester.state(find.byType(GoogleMap));
      await tester.tap(find.text('Ride'));
      await advance();
      expect(find.text('Choose a ride'), findsOneWidget);
      expect(find.byType(GoogleMap), findsOneWidget);
      await tester.tap(find.text('Choose pickup'));
      await advance();
      tester.widget<GoogleMap>(find.byType(GoogleMap)).onTap!(
        const LatLng(9.08, 7.40),
      );
      await advance();
      expect(find.text('Selected pickup location'), findsOneWidget);
      await tester.tap(find.byTooltip('Send instead'));
      await advance();
      await tester.tap(find.text('Switch'));
      await advance();
      expect(
        tester
            .widget<SimpleOrderForm>(find.byType(SimpleOrderForm))
            .initialPickupLat,
        9.08,
      );
      expect(find.text('Moving home?'), findsOneWidget);
      expect(tester.state(find.byType(GoogleMap)), same(map));
      await tester.tap(find.text('Moving home?'));
      await advance();
      expect(find.text('Load size'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await advance();
      for (final service in ['Dispatch Ride', 'Executive Bus Hire']) {
        await tester.tap(find.text(service));
        await advance();
        expect(find.text('Moving home?'), findsNothing);
        expect(
          find.text('Request a quote'),
          service == 'Executive Bus Hire' ? findsOneWidget : findsNothing,
        );
        expect(tester.state(find.byType(GoogleMap)), same(map));
        await tester.tap(find.byType(BackButton));
        await advance();
      }
      await tester.tap(find.text('Schedule'));
      await advance();
      final choices = tester.widgetList<ListTile>(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(ListTile),
        ),
      );
      expect(choices.skip(1).map((t) => (t.title as Text).data), [
        'Ride',
        'Dispatch Ride',
        'Send Goods',
      ]);
    },
  );

  testWidgets(
    'Ride keeps the map and payment choice as the panel closes and reopens for pins',
    (tester) async {
      const location = MethodChannel('flutter.baseflow.com/geolocator');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(location, (call) async => false);
      addTearDown(() => messenger.setMockMethodCallHandler(location, null));
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      Future<void> advance() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: EfataTheme.build(Brightness.light),
          home: const CustomerHomeScreen(),
        ),
      );
      await advance();
      final map = find.byType(GoogleMap);
      final original = tester.state(map);
      await tester.tap(find.text('Ride'));
      await advance();
      final handle = find.byKey(const ValueKey('booking-panel-handle'));
      final compactTop = tester.getTopLeft(handle).dy;
      expect(find.text('Cash').hitTestable(), findsNothing);
      await tester.drag(handle, const Offset(0, -520));
      await advance();
      expect(find.text('Schedule · Today').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Cash'));
      await advance();
      await tester.tap(find.text('Bank Transfer'));
      await advance();
      await tester.tap(find.byTooltip('Minimise booking panel'));
      await advance();
      expect(tester.getTopLeft(handle).dy, closeTo(compactTop, 1));
      final inset = tester.widget<GoogleMap>(map).padding.bottom;
      // Two identical pins exercise the local validation path without a
      // network request, fare quote, or booking.
      const point = LatLng(9.08, 7.40);
      tester.widget<GoogleMap>(map).onTap!(point);
      await advance();
      tester.widget<GoogleMap>(map).onTap!(point);
      await advance();
      expect(
        find.text('Choose a different destination.').hitTestable(),
        findsOneWidget,
      );
      expect(tester.widget<GoogleMap>(map).padding.bottom, greaterThan(inset));
      await tester.tap(find.byTooltip('Expand booking panel'));
      await advance();
      expect(find.text('Bank Transfer').hitTestable(), findsOneWidget);
      expect(tester.state(map), same(original));
      await tester.tap(find.byType(BackButton));
      await advance();
      expect(tester.state(map), same(original));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'long job and order text, amounts and prior trip details fit narrow screens',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 710));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const order = EfataOrder(
        id: 'test-order',
        status: 'completed',
        pickup: 'A long pickup location next to the airport',
        dropoff: 'Destination with a long building name and instructions',
        item: 'Fragile load',
        vehicleType: 'Van',
        paymentMethod: 'Cash on Delivery',
        amount: 12500,
        unreadForCustomer: 1,
        unreadForDriver: 2,
      );
      for (final driver in [true, false]) {
        await tester.pumpWidget(
          MaterialApp(
            home: DashboardStage(
              driver: driver,
              index: 1,
              onTab: (_) {},
              home: (_, toggle) => const SizedBox(),
              profile: const SizedBox(),
              history: SingleChildScrollView(
                child: TripCard(
                  order: order,
                  driver: driver,
                  current: false,
                  status: 'Completed',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('₦12,500'), findsOneWidget);
        final map = tester.state(find.byType(GoogleMap));
        await tester.tap(find.text('View details'));
        await tester.pumpAndSettle();
        expect(
          find.text(driver ? 'Job details' : 'Order details'),
          findsOneWidget,
        );
        expect(find.text('Fragile load'), findsOneWidget);
        expect(tester.state(find.byType(GoogleMap)), same(map));
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
      }
    },
  );
}
