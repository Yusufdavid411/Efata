import 'package:flutter/material.dart';
import 'package:logistics_app/shared/theme/efata_palette.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logistics_app/features/booking/customer/widgets/customer_service_grid.dart';

void main() {
  const services = [
    'Ride',
    'Efata Executive',
    'Dispatch Ride',
    'Send Goods',
    'Executive Bus Hire',
    'Interstate Travel',
    'Interstate Cargo',
  ];
  Widget grid(
    double width,
    double scale,
    bool mapMode,
    List<String> selected,
  ) => MaterialApp(
    home: Scaffold(
      body: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: SingleChildScrollView(
          child: SizedBox(
            width: width,
            child: CustomerServiceGrid(
              mapMode: mapMode,
              openRide: () => selected.add(services[0]),
              openExecutive: () => selected.add(services[1]),
              openDispatch: () => selected.add(services[2]),
              sendGoods: () => selected.add(services[3]),
              openExecutiveBus: () => selected.add(services[4]),
              openTravel: () => selected.add(services[5]),
              openCargo: () => selected.add(services[6]),
            ),
          ),
        ),
      ),
    ),
  );
  testWidgets('seven services are grouped in order, with scheduling separate', (
    tester,
  ) async {
    final tapped = <String>[];
    await tester.pumpWidget(grid(340, 1, false, tapped));
    expect(find.text('Schedule Pickup'), findsNothing);
    expect(find.byIcon(Icons.two_wheeler_rounded), findsOneWidget);
    expect(find.text('Loads & moves'), findsOneWidget);
    for (final group in [
      ['Ride', 'Efata Executive'],
      ['Dispatch Ride', 'Send Goods', 'Executive Bus Hire'],
      ['Interstate Travel', 'Interstate Cargo'],
    ]) {
      double previous = -1;
      for (final label in group) {
        final target = find.text(label);
        expect(tester.getCenter(target).dx, greaterThan(previous));
        previous = tester.getCenter(target).dx;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pump();
      }
    }
    expect(tapped, services);
    expect(tester.takeException(), isNull);
  });
  testWidgets('labels fit narrow and accessible layouts on both backgrounds', (
    tester,
  ) async {
    for (final width in [270.0, 300.0, 324.0, 340.0, 376.0]) {
      for (final scale in [1.0, 1.15, 1.5, 2.0]) {
        for (final dark in [false, true]) {
          await tester.pumpWidget(grid(width, scale, dark, []));
          expect(
            tester.takeException(),
            isNull,
            reason: 'width $width, scale $scale, dark $dark',
          );
          for (final label in services) {
            final text = tester.widget<Text>(find.text(label));
            expect(text.style?.color, EfataPalette.ink);
            expect(text.maxLines, isNull);
          }
        }
      }
    }
  });
}
