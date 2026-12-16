import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/core/services/app_notification_banner_service.dart';
import 'package:logistics_app/features/booking/customer/widgets/customer_service_grid.dart';

void main() {
  testWidgets('unreleased cards show only a temporary banner when tapped', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: AppNotificationBannerService.navigatorKey,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 340,
              child: CustomerServiceGrid(
                sendGoods: () => taps++,
                schedulePickup: () => taps++,
                openTravel: () => taps++,
                openCargo: () => taps++,
              ),
            ),
          ),
        ),
      ),
    );
    for (final name in [
      'Efata Executives',
      'Dispatch Ride',
      'Send Goods',
      'Executive Bus Hire',
      'Schedule Pickup',
      'Interstate Travel',
      'Interstate Cargo',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Executive Bus Hire'), findsOneWidget);
    expect(find.text('Executive bus rental'), findsNothing);
    expect(find.text('Coming soon'), findsNothing);
    expect(find.byType(BackdropFilter), findsNWidgets(7));
    for (final service in [
      'Efata Executives',
      'Dispatch Ride',
      'Executive Bus Hire',
    ]) {
      await tester.tap(find.text(service));
      await tester.pumpAndSettle();
      expect(find.text('Coming soon'), findsOneWidget);
      expect(find.text('$service coming soon.'), findsOneWidget);
      expect(taps, 0);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Coming soon'), findsNothing);
    }
    await tester.tap(find.text('Send Goods'));
    expect(taps, 1);
  });

  testWidgets('small screens with larger text do not overflow', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Center(
              child: SizedBox(
                width: 270,
                child: CustomerServiceGrid(
                  sendGoods: () {},
                  schedulePickup: () {},
                  openTravel: () {},
                  openCargo: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
