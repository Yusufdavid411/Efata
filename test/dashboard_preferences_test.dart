import 'package:logistics_app/features/driver/vehicle_inspection_screen.dart';
import 'package:logistics_app/features/driver/driver_onboarding_screen.dart';
import 'package:logistics_app/features/driver/widgets/verified_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/core/controllers/app_settings_controller.dart';
import 'package:logistics_app/core/models/efata_api_models.dart';
import 'package:logistics_app/features/booking/customer/widgets/customer_summary_card.dart';
import 'package:logistics_app/shared/widgets/trip_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a replacement licence never inherits the previous badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: VehicleInspectionScreen(
          initialProfile: const {
            'licenseUrl': 'old',
            'licenseReviewStatus': 'verified',
          },
          uploadPhoto: () async => 'replacement',
          onSubmit: (_) async {},
        ),
      ),
    );
    expect(find.text('Licence verified'), findsOneWidget);
    await tester.tap(find.text('Replace driver licence'));
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedBadge), findsNothing);
  });
  testWidgets(
    'setup badges reflect confirmed steps, including partial licence review',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final status in ['pending', 'rejected', 'approved']) {
        await tester.pumpWidget(
          MaterialApp(
            home: DriverOnboardingScreen(
              key: ValueKey(status),
              readAccount: () async => EfataAccount.fromJson({
                'role': 'driver',
                'emailVerified': status != 'pending',
                'email': 'driver@example.org',
                'phone': '123',
                'driverProfile': {
                  'verificationStatus': status,
                  'licenseReviewStatus': status == 'pending'
                      ? 'pending'
                      : 'verified',
                },
              }),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byType(VerifiedBadge),
          status == 'pending' ? findsNothing : findsNWidgets(2),
        );
        expect(
          find.text('Licence verified'),
          status == 'rejected' ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Verified'),
          findsNWidgets(
            status == 'pending'
                ? 0
                : status == 'approved'
                ? 2
                : 1,
          ),
        );
        expect(
          find.ancestor(
            of: find.text('Driver details'),
            matching: find.byType(Card),
          ),
          findsNothing,
        );
      }
    },
  );

  test(
    'preferences are per account and unsynced edits survive stale server data',
    () async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppSettingsController();
      final first = EfataAccount.fromJson({
        'uid': 'first',
        'preferences': {
          'mapBackground': true,
          'orderNotificationsEnabled': false,
        },
      });
      await controller.useAccount(first);
      expect(controller.mapBackground, isTrue);
      expect(controller.orderNotificationsEnabled, isFalse);
      await controller.updateMapBackground(false);
      await controller.useAccount(EfataAccount.fromJson({'uid': 'second'}));
      expect(controller.mapBackground, isFalse);
      expect(controller.orderNotificationsEnabled, isTrue);
      await controller.useAccount(first);
      expect(controller.mapBackground, isFalse);
      expect(controller.orderNotificationsEnabled, isFalse);
    },
  );

  const order = EfataOrder(
    id: 'one',
    status: 'in_transit',
    pickup: 'Main gate',
    dropoff: 'Station',
    item: 'Fragile load',
    vehicleType: 'Van',
    paymentMethod: 'Cash',
    amount: 2500,
    unreadForCustomer: 0,
    unreadForDriver: 0,
  );

  for (final driver in [false, true]) {
    testWidgets(
      'current ${driver ? "job" : "order"} expands before opening the map',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 680));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var opened = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  TripCard(
                    order: order,
                    driver: driver,
                    status: 'In transit',
                    current: true,
                    onOpen: () => opened = true,
                  ),
                ],
              ),
            ),
          ),
        );
        expect(find.text('Fragile load'), findsNothing);
        expect(find.text('Station'), findsOneWidget);
        await tester.tap(find.text('In transit'));
        await tester.pumpAndSettle();
        expect(find.text('Fragile load'), findsOneWidget);
        expect(opened, isFalse);
        await tester.tap(find.text(driver ? 'Open job' : 'Track order'));
        expect(opened, isTrue);
      },
    );
  }

  testWidgets('overview selects a status and clears it', (tester) async {
    DeliveryGroup? filter;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => CustomerSummaryCard(
              orders: const [order],
              filter: filter,
              onFilter: (value) => update(() => filter = value),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Active'));
    await tester.pumpAndSettle();
    expect(filter, DeliveryGroup.active);
    await tester.tap(find.text('Show all'));
    expect(filter, isNull);
  });
}
