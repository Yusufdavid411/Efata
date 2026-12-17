import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/core/models/efata_api_models.dart';
import 'package:logistics_app/features/booking/customer/ride_booking_screen.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:logistics_app/shared/widgets/service_vehicle_preview.dart';

void main() {
  Widget option(
    String service, {
    bool selected = false,
    bool available = false,
    required VoidCallback tap,
  }) => MaterialApp(
    home: Scaffold(
      body: RideOptionCard(
        option: EfataRideOption(
          rideClass: service,
          name: service == 'dispatch' ? 'Dispatch Ride' : 'Standard ride',
          fare: 5128,
          nearbyDrivers: available ? 1 : 0,
          seats: service == 'dispatch' ? 0 : 4,
        ),
        selected: selected,
        canBook: available,
        fareAvailable: true,
        onTap: tap,
      ),
    ),
  );
  testWidgets(
    'busy ride retains colour and price without a visible border or booking tap',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(option('standard', tap: () => taps++));
      expect(find.text('₦5128'), findsOneWidget);
      expect(tester.widget<Image>(find.byType(Image)).opacity, isNull);
      final card = tester.widget<Card>(find.byType(Card));
      expect(card.color, Colors.transparent);
      expect(
        (card.shape as RoundedRectangleBorder).side.color,
        Colors.transparent,
      );
      await tester.tap(find.text('Standard ride'), warnIfMissed: false);
      expect(taps, 0);
    },
  );
  testWidgets(
    'selected ride has green outline; busy Dispatch remains a service switch',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        option('standard', selected: true, available: true, tap: () => taps++),
      );
      expect(
        (tester.widget<Card>(find.byType(Card)).shape as RoundedRectangleBorder)
            .side
            .color,
        EfataPalette.brandAccent,
      );
      await tester.pumpWidget(option('dispatch', tap: () => taps++));
      await tester.tap(find.text('Dispatch Ride'));
      expect(taps, 1);
    },
  );
  testWidgets('vehicle preview cycles front, side and rear artwork', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ServiceVehiclePreview(service: 'goods')),
      ),
    );
    expect(find.bySemanticsLabel('front vehicle view'), findsOneWidget);
    await tester.tap(find.byTooltip('View vehicle from another angle'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('side vehicle view'), findsOneWidget);
    await tester.tap(find.byTooltip('View vehicle from another angle'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('rear vehicle view'), findsOneWidget);
  });
}
